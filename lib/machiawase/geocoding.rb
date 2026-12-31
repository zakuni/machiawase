require 'uri'
require 'geocoder/lookups/nominatim'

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
  end

  # Nominatim (OpenStreetMap) needs no API key, but its usage policy requires an
  # identifying User-Agent, at most one request per second, and caching.
  # https://operations.osmfoundation.org/policies/nominatim/
  module NominatimThrottle
    LOCK = Mutex.new
    INTERVAL = 1.0

    @@next_at = 0

    private

    # Only called on a cache miss.
    def make_api_request(query)
      LOCK.synchronize do
        now  = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        wait = @@next_at - now
        sleep wait if wait > 0
        @@next_at = Process.clock_gettime(Process::CLOCK_MONOTONIC) + INTERVAL
      end
      super
    end
  end
  Geocoder::Lookup::Nominatim.prepend NominatimThrottle

  # Defaults, applied once at load time. Call Geocoder.configure afterwards to override.
  # Geocoder expects proxies without a scheme.
  Geocoder.configure(
    :lookup       => :nominatim,
    :language     => :ja,
    :timeout      => 10,
    :use_https    => true,
    :https_proxy  => URI('https://nominatim.openstreetmap.org').find_proxy&.to_s&.sub(%r{\Ahttps?://}, ''),
    :http_headers => { 'User-Agent' => "machiawase/#{VERSION} (https://github.com/zakuni/machiawase)" },
    :cache        => {},
    :always_raise => :all
  )
end
