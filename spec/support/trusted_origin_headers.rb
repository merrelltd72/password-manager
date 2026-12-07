# frozen_string_literal: true

# OriginVerification rejects state-changing requests that carry neither an
# Origin nor a same-origin Sec-Fetch-Site header, as a browser would always send
# one. Request specs send a trusted Origin by default so each example doesn't
# have to; pass `headers: { 'Origin' => nil }` (or another value) to override it.
module TrustedOriginHeaders
  TRUSTED_ORIGIN = 'http://www.example.com' # the integration session's default host

  %i[post patch put delete].each do |verb|
    define_method(verb) do |path, **options|
      options[:headers] = { 'Origin' => TRUSTED_ORIGIN }.merge(options[:headers] || {})
      super(path, **options)
    end
  end
end

RSpec.configure do |config|
  config.include TrustedOriginHeaders, type: :request
end
