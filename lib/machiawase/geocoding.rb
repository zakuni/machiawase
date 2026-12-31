require 'uri'
require 'geocoder/lookups/nominatim'
require 'geocoder/lookups/location_iq'

module Machiawase
  # Raised when a given place name cannot be found.
  class PlaceNotFound < StandardError
    attr_reader :place_name

    def initialize(place_name)
      @place_name = place_name
      super("place not found: #{place_name}")
    end
  end

  # Raised when the geocoding service cannot be used. See #cause for the original error.
  class GeocodingError < StandardError
    CAUSES = [Geocoder::Error, SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError]

    def self.wrap
      yield
    rescue *CAUSES => e
      raise new("geocoding failed: #{e.message}")
    end

    # Yields the lookup to use. If LocationIQ cannot be used, such as when over its limit, tries
    # again with Nominatim. Not finding a place is not a failure: both have the same data.
    def self.with_fallback
      lookup = Geocoder.config.lookup
      wrap { yield lookup }
    rescue self => error
      raise unless lookup == :location_iq
      Geocoder.log(:warn, "LocationIQ: #{error.message}; trying Nominatim")
      begin
        wrap { yield :nominatim }
      rescue self
        raise error
      end
    end
  end

  # Nominatim (OpenStreetMap) needs no API key, but its usage policy requires an
  # identifying User-Agent, at most one request per second, and caching.
  # https://operations.osmfoundation.org/policies/nominatim/
  #
  # LocationIQ is a subclass of it, and its free plan allows 60 requests per minute.
  module NominatimThrottle
    LOCK     = Mutex.new
    INTERVAL = 1.0
    NEXT_AT  = Hash.new(0) # by host

    private

    # Only called on a cache miss.
    def make_api_request(query)
      wait = LOCK.synchronize do
        now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        at  = [now, NEXT_AT[configured_host]].max
        NEXT_AT[configured_host] = at + INTERVAL
        at - now
      end
      sleep wait
      super
    end
  end
  Geocoder::Lookup::Nominatim.prepend NominatimThrottle

  # LocationIQ answers with an error object, which Geocoder would take for a place.
  module LocationIqErrors
    NOT_FOUND = 'Unable to geocode'

    private

    def results(query)
      super.reject do |result|
        error = result['error']
        raise_error(Geocoder::Error, error) if error && error != NOT_FOUND
        error
      end
    end

    # Geocoder caches only successful responses, but not finding a place is an answer too.
    def valid_response?(response)
      super || (response.code.to_i == 404 && response.body.to_s.include?(NOT_FOUND))
    end
  end
  Geocoder::Lookup::LocationIq.prepend LocationIqErrors

  # A cache whose entries expire, because the free plan of LocationIQ allows caching for up to 48 hours.
  class ExpiringCache
    TTL = 48 * 60 * 60

    def initialize
      @entries = {} # Oldest first.
      @lock    = Mutex.new
    end

    def [](key)
      synchronize { @entries[key]&.first }
    end

    def []=(key, value)
      synchronize do
        @entries.delete(key)
        @entries[key] = [value, Time.now + TTL]
      end
    end

    def delete(key)
      synchronize { @entries.delete(key)&.first }
    end

    def keys
      synchronize { @entries.keys }
    end

    private

    def synchronize
      @lock.synchronize do
        @entries.shift while @entries.any? && @entries.first.last.last <= Time.now
        yield
      end
    end
  end

  # LocationIQ is used first if there is a key for it. See also GeocodingError.with_fallback.
  location_iq_key = ENV['LOCATIONIQ_API_KEY'].to_s.strip
  lookup, host = location_iq_key.empty? ? [:nominatim, 'nominatim.openstreetmap.org'] : [:location_iq, 'us1.locationiq.com']

  # Defaults, applied once at load time. Call Geocoder.configure afterwards to override.
  # Geocoder expects proxies without a scheme.
  Geocoder.configure(
    :lookup       => lookup,
    :location_iq  => { :api_key => location_iq_key },
    :language     => :ja,
    :timeout      => 10,
    :use_https    => true,
    :https_proxy  => URI("https://#{host}").find_proxy&.to_s&.sub(%r{\Ahttps?://}, ''),
    :http_headers => { 'User-Agent' => "machiawase/#{VERSION} (https://github.com/zakuni/machiawase)" },
    :cache        => ExpiringCache.new,
    :always_raise => :all
  )
end
