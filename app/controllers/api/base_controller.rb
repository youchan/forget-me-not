# ブラウザ以外から呼ぶ API の土台。セッションは使わず、
# Authorization: Bearer <トークン> だけで認証する。
class Api::BaseController < ActionController::API
  include ActionController::HttpAuthentication::Token::ControllerMethods

  before_action :authenticate_token

  private

  attr_reader :current_user

  def authenticate_token
    api_token = authenticate_with_http_token { |token, _options| ApiToken.authenticate(token) }

    if api_token
      api_token.touch_last_used
      @current_user = api_token.user
    else
      response.headers["WWW-Authenticate"] = 'Bearer realm="forget-me-not"'
      render json: { error: "APIトークンが正しくないで" }, status: :unauthorized
    end
  end
end
