require File.expand_path 'test_helper', File.dirname(__FILE__)
require 'logger'
require 'rbconfig'

class TestGeocoding < Minitest::Test
  include Machiawase

  Response = Struct.new(:code, :body) do
    def [](_header) = nil
  end

  # Answers requests to LocationIQ without the network. Returns the requested URLs.
  # Nominatim is down unless given a body.
  def with_location_iq(code, body, nominatim: nil)
    urls = []
    Geocoder::Lookup::LocationIq.define_method(:make_api_request) do |query|
      urls << URI(query_url(query))
      Response.new(code.to_s, JSON.generate(body))
    end
    nominatim_lookup = Geocoder::Lookup.get(:nominatim)
    nominatim_lookup.define_singleton_method(:make_api_request) do |_query|
      nominatim ? Response.new('200', JSON.generate(nominatim)) : raise(SocketError, 'nominatim is down')
    end
    Geocoder.configure(:logger => Logger.new(File::NULL))
    Geocoder.configure(:lookup => :location_iq, :location_iq => { :api_key => 'secret'})
    yield
    urls
  ensure
    nominatim_lookup.singleton_class.remove_method(:make_api_request)
    nominatim_lookup.cache.expire(:all) # Both services share it.
    Geocoder.configure(:lookup => :test, :logger => :kernel)
    Geocoder::Lookup::LocationIq.remove_method(:make_api_request)
  end

  def test_location_iq_not_found
    with_location_iq(404, { 'error' => 'Unable to geocode' }) do
      assert_raises(PlaceNotFound) { Place.find('どこか') }
      assert_nil Place.new(0, 0).address
      assert_nil Station.nearest(0, 0)
    end
  end

  def test_location_iq_failures
    { 401 => 'Invalid key', 403 => 'Access restricted', 429 => 'Rate Limited Day', 500 => 'Unknown error' }.each do |code, message|
      with_location_iq(code, { 'error' => message }) do
        [-> { Place.find('横浜') }, -> { Place.new(1, 1).address }, -> { Station.nearest(1, 1) }].each do |lookup|
          error = assert_raises(GeocodingError, &lookup)
          refute_includes error.message, 'secret'
          refute_includes error.message, 'nominatim'
        end
      end
    end
  end

  def test_falls_back_to_nominatim
    station = { 'class' => 'railway', 'type' => 'station', 'name' => '仙台', 'display_name' => '仙台, 宮城県',
                'lat' => '38.26', 'lon' => '140.88' }
    with_location_iq(429, { 'error' => 'Rate Limited Day' }, nominatim: [station]) do
      assert_equal '仙台, 宮城県', Place.find('仙台駅').address
      assert_equal '仙台, 宮城県', Place.new(38.26, 140.88).address
      assert_equal '仙台駅', Station.nearest(38.26, 140.88).name
    end
  end

  def test_does_not_fall_back_when_not_found
    urls = with_location_iq(404, { 'error' => 'Unable to geocode' }, nominatim: [{ 'lat' => '1', 'lon' => '1' }]) do
      2.times { assert_raises(PlaceNotFound) { Place.find('どこか') } }
    end
    assert_equal 1, urls.size, 'the second one should come from the cache'
  end

  def test_location_iq_address
    urls = with_location_iq(200, { 'display_name' => '赤坂', 'lat' => '35.6', 'lon' => '139.7' }) do
      assert_equal '赤坂', Place.new(35.6, 139.7).address
    end
    assert_equal '17', URI.decode_www_form(urls.first.query).to_h['zoom']
  end

  def test_location_iq_nearby
    station = { 'name' => '仙台', 'lat' => '38.26', 'lon' => '140.88', 'distance' => 27 }
    urls = with_location_iq(200, [station]) do
      2.times { assert_equal '仙台駅', Station.nearest(38.2, 140.9).name }
    end
    assert_equal 1, urls.size, 'the second one should come from the cache'
    assert_equal '/v1/nearby', urls.first.path
    params = URI.decode_www_form(urls.first.query).to_h
    assert_equal %w[38.2 140.9 10000 railway_station secret], params.values_at('lat', 'lon', 'radius', 'tag', 'key')
  end

  def test_lookup_depends_on_the_key
    code = "require 'machiawase'; print Geocoder.config.lookup"
    { nil => 'nominatim', '' => 'nominatim', 'secret' => 'location_iq' }.each do |key, lookup|
      command = [RbConfig.ruby, '-I', File.expand_path('../lib', __dir__), '-e', code]
      assert_equal lookup, IO.popen({ 'LOCATIONIQ_API_KEY' => key }, command, &:read)
    end
  end

  def test_cache_expires
    cache = ExpiringCache.new
    now = Time.now
    at = ->(seconds, &block) do
      original = Time.method(:now)
      Time.define_singleton_method(:now) { now + seconds }
      block.call
    ensure
      Time.define_singleton_method(:now, original)
    end
    at.(0) { cache['a'] = 1 }
    at.(60) { cache['b'] = 2 }
    at.(ExpiringCache::TTL - 1) { assert_equal [1, 2], [cache['a'], cache['b']] }
    at.(ExpiringCache::TTL) { assert_equal [nil, 2], [cache['a'], cache['b']] }
    at.(ExpiringCache::TTL + 60) { assert_empty cache.keys }
  end
end
