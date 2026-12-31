module Machiawase
  # Finds stations by a name such as "仙台駅", or by a position.
  #
  # Searching for the name as it is can match a restaurant with a similar name,
  # because stations are registered as just "仙台".
  module Station
    # The special phrase that makes Nominatim return only stations.
    PHRASE = '[railway=station]'
    TYPES  = [%w[railway station], %w[railway halt], %w[building train_station]]

    # What to search for, in order, until a station is found.
    QUERIES = {
      # The plain name finds most stations. The phrase finds the rest, such as 仙台,
      # but misses many others, so it takes both.
      :nominatim   => ['%s', "%s #{PHRASE}"],
      # A separate 駅 works as a phrase here, and also finds 東京, which the others do not.
      :location_iq => ['%s 駅', '%s'],
    }

    # @return [Geocoder::Result::Base, nil] nil if there is no station in Japan with exactly that name.
    def self.find(name, lookup = Geocoder.config.lookup)
      queries = QUERIES[lookup] or return
      name = to_utf8(name)
      return unless name.end_with?('駅')
      query = name.delete_suffix('駅').strip
      station_name = query.split.last # "宮城県 仙台駅" is fine too.
      return unless station_name

      # Only Japan, as 岡山 is a station in Taiwan too.
      queries.lazy.flat_map { |format|
        Geocoder.search(format.sub('%s') { query }, :lookup => lookup, :params => { :countrycodes => 'jp', :limit => 40 })
      }.find do |result|
        TYPES.include?(result.data.values_at('class', 'type')) && name_of(result) == station_name
      end
    end

    # @return [Place, nil] the nearest station, or nil if there is none within 10 km.
    # @raise [GeocodingError] if the geocoding service cannot be used.
    def self.nearest(lat, lon)
      GeocodingError.with_fallback do |lookup|
        # LocationIQ returns the nearest ones first. Nominatim returns any 40, so start with
        # an area small enough to get every station in it. Each step costs a second.
        steps = lookup == :location_iq ? [10] : [1, 3, 10]
        steps.lazy.filter_map { |km|
          stations = around(lat, lon, km, lookup).reject { |result| name_of(result).empty? }
          nearest  = stations.min_by { |result| distance(lat, lon, result) }
          # The area may be a square, whose corners are farther away than km.
          nearest if nearest && distance(lat, lon, nearest) <= km
        }.map { |result|
          Place.new(*result.coordinates, name: "#{name_of(result)}駅", address: result.address)
        }.first
      end
    end

    def self.around(lat, lon, km, lookup)
      if lookup == :location_iq
        params = { :tag => 'railway_station', :radius => km * 1000, :limit => 50 }
        LocationIqNearby.new.search([lat, lon], :params => params)
      else
        south, west, north, east = Geocoder::Calculations.bounding_box([lat, lon], km, :units => :km)
        params = { :viewbox => [west, south, east, north].join(','), :bounded => 1, :limit => 40 }
        Geocoder.search(PHRASE, :lookup => lookup, :params => params)
      end
    end
    private_class_method :around

    def self.distance(lat, lon, result)
      Geocoder::Calculations.distance_between([lat, lon], result.coordinates, :units => :km)
    end
    private_class_method :distance

    # The name of a station without 駅, or an empty string if it has none.
    def self.name_of(result)
      # Search results of LocationIQ have no name, but the address starts with it.
      name = result.data.fetch('name') { result.address.to_s.split(',').first }
      name.to_s.delete_suffix('駅')
    end
    private_class_method :name_of

    # The nearby API of LocationIQ, which Geocoder does not support.
    # https://docs.locationiq.com/reference/nearby-poi-api
    class LocationIqNearby < Geocoder::Lookup::LocationIq
      def handle
        :location_iq
      end

      private

      def base_query_url(_query)
        "#{protocol}://#{configured_host}/v1/nearby?"
      end

      def result_class
        Geocoder::Result::LocationIq
      end
    end
    private_constant :LocationIqNearby

    # Command line arguments are not UTF-8 when the locale is not, such as LANG=C.
    def self.to_utf8(name)
      if [Encoding::BINARY, Encoding::US_ASCII].include?(name.encoding)
        name.dup.force_encoding(Encoding::UTF_8)
      else
        name.encode(Encoding::UTF_8)
      end
    end
    private_class_method :to_utf8
  end
end
