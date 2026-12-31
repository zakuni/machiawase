require File.expand_path 'test_helper', File.dirname(__FILE__)

class TestStation < Minitest::Test
  include Machiawase

  # Stations are only looked up with Nominatim, so stand in for it without the network.
  def with_nominatim(stubs)
    searched = []
    original = Geocoder.method(:search)
    Geocoder.define_singleton_method(:search) do |query, options = {}|
      searched << [query, options.dig(:params, :countrycodes)]
      stubs.fetch(query).map { |data| Geocoder::Result::Test.new(data) }
    end
    Geocoder.configure(:lookup => :nominatim)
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
end
