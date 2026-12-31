module Machiawase
  # Finds a station in Japan by a name such as "仙台駅".
  #
  # Searching Nominatim for the name as it is can match a restaurant with a similar name,
  # because stations are registered as just "仙台".
  module Station
    # The special phrase that makes Nominatim return only stations.
    PHRASE = '[railway=station]'
    TYPES  = [%w[railway station], %w[railway halt], %w[building train_station]]

    # @return [Geocoder::Result::Nominatim, nil] nil if there is no station with exactly that name.
    def self.find(name)
      return unless Geocoder.config.lookup == :nominatim # The search below is specific to it.
      name = to_utf8(name)
      return unless name.end_with?('駅')
      query = name.delete_suffix('駅').strip
      station_name = query.split.last # "宮城県 仙台駅" is fine too.
      return unless station_name

      # The plain name finds most stations. The phrase finds the rest, such as 仙台, but
      # misses many others, so it takes both. Only Japan, as 岡山 is a station in Taiwan too.
      [query, "#{query} #{PHRASE}"].lazy.flat_map { |q|
        Geocoder.search(q, :params => { :countrycodes => 'jp', :limit => 40 })
      }.find do |result|
        TYPES.include?(result.data.values_at('class', 'type')) &&
          result.data['name'].to_s.delete_suffix('駅') == station_name
      end
    end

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
