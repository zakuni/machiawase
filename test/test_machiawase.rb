#!/usr/bin/env ruby
# -*- coding: utf-8 -*-
require File.expand_path 'test_helper', File.dirname(__FILE__)

class TestMachiawase < Minitest::Test
  def test_where
    assert_kind_of Machiawase::Place, Machiawase.where("横浜", "東京")
    assert_in_delta 35.5, Machiawase.where("横浜", "東京").lat
    assert_equal "東京都", Machiawase.where("横浜", "東京").address
  end

  def test_where_with_unknown_place
    error = assert_raises(Machiawase::PlaceNotFound) { Machiawase.where("横浜", "どこか") }
    assert_equal "どこか", error.place_name
  end

  def test_errors_are_raised
    original = Geocoder.method(:search)
    Geocoder.define_singleton_method(:search) { |*| raise SocketError }
    error = assert_raises(Machiawase::GeocodingError) { Machiawase.where("横浜") }
    assert_kind_of SocketError, error.cause
    assert_raises(Machiawase::GeocodingError) { Machiawase::Place.new(1, 1).address }
  ensure
    Geocoder.define_singleton_method(:search, original)
  end

  def test_throttle_overrides_an_existing_method
    method = Geocoder::Lookup::Nominatim.instance_method(:make_api_request)
    assert_equal Machiawase::NominatimThrottle, method.owner
    assert method.super_method
  end
end
