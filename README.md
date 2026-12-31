# Machiawase

Provides command line usage and library to get a middle point of plural points.

Requires Ruby 3.1 or later. No API key is needed: places are looked up with
[Nominatim](https://nominatim.org/) (© OpenStreetMap contributors), at most one request per second.

If the environment variable `LOCATIONIQ_API_KEY` is set, [LocationIQ](https://locationiq.com/) is used first,
and Nominatim only when LocationIQ cannot be used, such as when over its limit.
Its free plan requires a link to it on commercial websites, and allows caching for up to 48 hours
(results are cached in memory for that long).

## Installation

Add this line to your application's Gemfile:

    gem 'machiawase'

And then execute:

    $ bundle

Or install it yourself as:

    $ gem install machiawase

## Usage
### As a Command

    $ machiawase PLACE_A PLACE_B

e.g.

    $ machiawase London Berlin

or

    $ machiawase 横浜 東京 川崎

### As a Library

```ruby
place = Machiawase.where('渋谷駅', '東京駅')
place.address
place.lat
```

To know which place each name was matched to, find the places first.

```ruby
places = ['渋谷駅', '東京駅'].map { |name| Machiawase::Place.find(name) }
places.first.address
Machiawase::Rendezvous.new(*places).place
```

With Nominatim or LocationIQ, a name that ends with 駅 is looked up as a station in Japan first.
`Machiawase::Station.nearest(lat, lon)` returns the nearest station within 10 km, or `nil`.

`Machiawase.where` and `Machiawase::Place.find` raise `Machiawase::PlaceNotFound` for an unknown place
and `Machiawase::GeocodingError` when the geocoding service cannot be used.

To use another geocoding service, call `Geocoder.configure` after requiring machiawase.

see <https://rubydoc.info/gems/machiawase>

## Contributing

1. Fork it
2. Create your feature branch (`git checkout -b my-new-feature`)
3. Commit your changes (`git commit -am 'Added some feature'`)
4. Push to the branch (`git push origin my-new-feature`)
5. Create new Pull Request
