#!/usr/bin/env ruby
# -*- coding: utf-8 -*-
require 'json'
require 'geocoder'
require 'msgpack'
require 'machiawase/version'
require 'machiawase/geocoding'
require 'machiawase/place'
require 'machiawase/rendezvous'

# @author {https://github.com/zakuni zakuni}
module Machiawase

  # @param argv [Array<Place>] the array of places.
  # @return [Place] the place to rendezvous.
  # @raise [PlaceNotFound] if one of the addresses cannot be found.
  # @raise [GeocodingError] if the geocoding service cannot be used.
  def self.where(*addresses)
    places = Array.new
    addresses.each do |address|
      g = Place.geocode(address)
      raise PlaceNotFound.new(address) if g['lat'].nil? || g['lon'].nil?
      places << Place.new(g['lat'], g['lon'])
    end
    m = Rendezvous.new(*places)
    m.place
  end
end
