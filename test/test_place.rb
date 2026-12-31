#!/usr/bin/env ruby
# -*- coding: utf-8 -*-
require File.expand_path 'test_helper', File.dirname(__FILE__)

class TestPlace < Minitest::Test
  include Machiawase

  def test_address
    assert_equal "東京都", Place.new(35.4437078, 139.6380256).address
    assert_nil Place.new(nil, nil).address
  end

  def test_geocode
    assert_equal({"lat" => 35.4, "lon" => 139.6}, Place.geocode('横浜'))
    assert_equal({"lat" => nil, "lon" => nil}, Place.geocode(''))
    assert_equal({"lat" => nil, "lon" => nil}, Place.geocode(nil))
  end

  def test_find
    place = Place.find('横浜')
    assert_equal ['横浜', '横浜市', 35.4, 139.6], [place.name, place.address, place.lat, place.lon]
    assert_raises(PlaceNotFound) { Place.find('どこか') }
  end

  def test_to_h
    assert_kind_of Hash, Place.new(0, 0).to_h
  end

  def test_to_json
    assert_kind_of String, Place.new(0, 0).to_json
  end
end
