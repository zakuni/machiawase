# -*- coding: utf-8 -*-
module Machiawase

  # @!attribute [r] name
  #   @return [String, nil] the name given to {Place.find}, or the name of a station.
  # @!attribute [r] address
  #   @return [String] the address.
  # @!attribute [r] google_map_url
  #   @return [String] the url of Google Map.
  # @!attribute [rw] lat
  #   @return the latitude.
  # @!attribute [rw] lon
  #   @return the longitude.
  class Place
    include Geocoder

    attr_reader :name, :google_map_url
    attr_accessor :lat, :lon

    def initialize(lat, lon, name: nil, address: nil)
      @lat            = lat
      @lon            = lon
      @name           = name
      @address        = address
      @google_map_url = "http://maps.google.co.jp/maps?q=#{@lat},#{@lon}&ll=#{@lat},#{@lon}&z=14&t=m&brcurrent=3,0x0:0x0,1"
    end

    def lat=(val)
      @lat          = val
      @address      = nil
    end

    def lon=(val)
      @lon          = val
      @address      = nil
    end

    # @return [Place] the place that matches the name, with the address it was matched to.
    # @raise [PlaceNotFound] if there is no such place.
    # @raise [GeocodingError] if the geocoding service cannot be used.
    def self.find(name)
      result = search(name)
      raise PlaceNotFound.new(name) unless result
      new(*result.coordinates, name: name, address: result.address)
    end

    # @return [Hash] geocode of given address.
    def self.geocode(address)
      lat, lon = search(address)&.coordinates
      {"lat" => lat, "lon" => lon}
    end

    def self.search(name)
      GeocodingError.with_fallback do |lookup|
        Station.find(name.to_s, lookup) || Geocoder.search(name, :lookup => lookup).first
      end
    end
    private_class_method :search

    def address
      @address ||= GeocodingError.with_fallback do |lookup|
        Geocoder.address([@lat, @lon], :lookup => lookup, :params => address_params(lookup))
      end
    end

    # @return [Hash] attributes with Hash format.
    def to_h
      {
        "latitude"     => @lat,
        "longitude"    => @lon,
        "address"      => address,
        "google_map"   => @google_map_url
      }
    end

    # @return [JSON] attributes with JSON format.
    def to_json
      JSON.pretty_generate(to_h)
    end

    def to_msgpack
      to_h.to_msgpack
    end

    private

    # For a house number, LocationIQ uses other data than OpenStreetMap, which mixes Japanese
    # and English such as "Minato, 東京, みなと". Ask only for the street (17) to avoid it.
    def address_params(lookup)
      lookup == :location_iq ? { :zoom => 17 } : {}
    end
  end
end
