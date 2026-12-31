require File.expand_path 'test_helper', File.dirname(__FILE__)

class TestStation < Minitest::Test
  include Machiawase

  # Stations are only looked up with these services, so stand in for them without the network.
  def with_nominatim(stubs, &block) = with_lookup(:nominatim, stubs, &block)

  def with_lookup(lookup, stubs)
    searched = []
    original = Geocoder.method(:search)
    Geocoder.define_singleton_method(:search) do |query, options = {}|
      searched << [query, options.dig(:params, :countrycodes)]
      stubs.fetch(query).map { |data| Geocoder::Result::Test.new(data) }
    end
    Geocoder.configure(:lookup => lookup)
    yield
    searched
  ensure
    Geocoder.configure(:lookup => :test)
    Geocoder.define_singleton_method(:search, original)
  end

  def result(name, address, type = 'station')
    { 'class' => type == 'station' ? 'railway' : 'boundary', 'type' => type,
      'name' => name, 'address' => address, 'coordinates' => [38.2, 140.8] }
  end

  def test_station_is_preferred_to_other_places
    stubs = { '仙台' => [result('仙台', '仙台市', 'administrative'), result('東仙台', '東仙台駅'), result('仙台', '仙台駅')] }
    searched = with_nominatim(stubs) do
      assert_equal '仙台駅', Place.find('仙台駅').address
      assert_equal '仙台市', Place.find('仙台').address
    end
    assert_equal [['仙台', 'jp'], ['仙台', nil]], searched
  end

  def test_station_found_only_among_stations
    stubs = { '宮城県 仙台' => [], '宮城県 仙台 [railway=station]' => [result('仙台', '仙台駅')] }
    with_nominatim(stubs) { assert_equal '仙台駅', Place.find('宮城県 仙台駅').address }
  end

  def test_name_in_other_encodings
    with_nominatim('仙台' => [result('仙台', '仙台駅')]) do
      ['仙台駅'.b, '仙台駅'.dup.force_encoding('US-ASCII'), '仙台駅'.encode('Windows-31J')].each do |name|
        assert_equal '仙台駅', Place.find(name).address
      end
    end
  end

  def test_falls_back_to_the_name_as_it_is
    stubs = { 'ソウル' => [], 'ソウル [railway=station]' => [], 'ソウル駅' => [result('ソウル駅', 'ソウル')], '駅' => [] }
    with_nominatim(stubs) do
      assert_equal 'ソウル', Place.find('ソウル駅').address
      assert_raises(PlaceNotFound) { Place.find('駅') }
    end
  end

  def test_location_iq
    # Its results have no name.
    station = result(nil, '東京, 丸の内, 日本').reject { |key, _| key == 'name' }
    other   = station.merge('address' => '東京タワー, 日本')
    searched = with_lookup(:location_iq, '東京 駅' => [other, station]) do
      assert_equal '東京, 丸の内, 日本', Place.find('東京駅').address
    end
    assert_equal [['東京 駅', 'jp']], searched
  end

  def nearest(*stations)
    results = stations.map { |name, lat| result(name, name).merge('coordinates' => [lat, 140.8]) }
    Geocoder::Lookup::Test.add_stub(Station::PHRASE, results)
    Station.nearest(38.2, 140.8)&.name
  end

  def test_nearest
    assert_equal '近い駅', nearest(['遠い', 38.208], ['近い', 38.203], [nil, 38.2])
    assert_equal '少し遠い駅', nearest(['少し遠い', 38.25])
    assert_nil nearest(['遠すぎる', 38.5])
    assert_nil nearest
  end
end
