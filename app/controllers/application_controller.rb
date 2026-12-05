# frozen_string_literal: true

# Configuration for ActionController
class ApplicationController < ActionController::Base
  include ErrorRendering
  include OriginVerification
  include RateLimiting

  # Token CSRF still protects HTML forms. API requests (JSON or multipart) are
  # covered by OriginVerification instead. This no longer relies on request.format,
  # which a `format` param can change.
  protect_from_forgery with: :exception, unless: :api_request?

  JWT_TTL = 30.minutes

  def current_user
    return @current_user if defined?(@current_user)

    token = cookies.signed[:jwt]
    @current_user = begin
      find_user(token) if token
    rescue JWT::ExpiredSignature, JWT::DecodeError
      nil
    end
  end

  def authenticate_user
    return if current_user

    render_error(:unauthorized, 'Unauthorized')
  end

  private

  def api_request?
    request.content_mime_type.in?([Mime[:json], Mime[:multipart_form]]) || request.format.json?
  end

  def generate_jwt_token(token)
    JWT.decode(
      token,
      jwt_secret_key,
      true,
      { algorithm: 'HS256' }
    )
  end

  def jwt_secret_key
    Rails.application.credentials.secret_key_base.presence ||
      ENV['SECRET_KEY_BASE'].presence ||
      Rails.application.secret_key_base
  end

  def find_user(token)
    payload = generate_jwt_token(token).first
    jti = payload['jti']
    return nil if jti.blank?

    session = UserSession.find_by(jti: jti)
    return nil unless session&.active?

    User.find_by(id: payload['user_id'])
  end

  def write_auth_cookie(jwt)
    cookies.signed[:jwt] = {
      value: jwt,
      httponly: true,
      secure: Rails.env.production?,
      same_site: :lax,
      expires: JWT_TTL.from_now
    }
  end

  def issue_jwt(user_id)
    jti = SecureRandom.uuid
    exp = JWT_TTL.from_now

    token = JWT.encode({ user_id: user_id, jti: jti, exp: exp.to_i },
                       jwt_secret_key, 'HS256')

    create_user_session(user_id, jti, exp)

    token
  end

  def create_user_session(user_id, jti, exp)
    UserSession.create!(
      user_id: user_id,
      jti: jti,
      expires_at: exp,
      ip: request.remote_ip,
      user_agent: request.user_agent
    )
  end
end
