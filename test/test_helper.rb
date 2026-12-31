require 'rubygems'
require 'minitest/autorun'
require 'minitest/reporters'
require 'minitest/pride'

$:.unshift File.expand_path '../lib', File.dirname(__FILE__)
require 'machiawase'

Minitest::Reporters.use! [Minitest::Reporters::DefaultReporter.new]

# Never touch the network from tests.
Geocoder.configure(:lookup => :test)
Geocoder::Lookup::Test.add_stub('横浜', [{ 'address' => '横浜市', 'coordinates' => [35.4, 139.6] }])
Geocoder::Lookup::Test.add_stub('東京', [{ 'coordinates' => [35.6, 139.8] }])
Geocoder::Lookup::Test.add_stub('どこか', [])
Geocoder::Lookup::Test.set_default_stub([{ 'address' => '東京都', 'coordinates' => [35.5, 139.7] }])
