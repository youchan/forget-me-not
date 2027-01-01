# ログインの画面とパスキーは認証サービス（auth/）にあり、ここは送り出しと戻りの受け取りだけを行う。
class SessionsController < ApplicationController
  def new
    redirect_to tasks_path if logged_in?
  end

  # GET /auth/sso/callback（OmniAuth が検証したログイン結果を受け取る）
  def create
    auth = request.env["omniauth.auth"]
    user = User.from_auth(uid: auth.uid, email: auth.info.email)

    reset_session
    session[:user_id] = user.id
    redirect_to tasks_path
  end

  # OmniAuth がログインに失敗したときに呼ぶ（config/initializers/omniauth.rb）
  def failure
    error = request.env["omniauth.error"]
    logger.error "ログイン失敗: #{request.env["omniauth.error.type"]} #{error&.class}: #{error&.message}"
    redirect_to sign_in_path, alert: "ログインに失敗したで。もう一回試してや"
  end

  # 認証サービスからもログアウトする。しないと、次に押したとき画面なしでログインできてしまう
  def destroy
    reset_session
    query = { client_id: Rails.configuration.x.oidc_client_id, post_logout_redirect_uri: sign_in_url }.to_query
    redirect_to "#{Rails.configuration.x.auth_logout_url}?#{query}", allow_other_host: true, status: :see_other
  end
end
