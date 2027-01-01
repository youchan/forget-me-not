# 他のアプリからのログアウト（OpenID Connect の end_session_endpoint）。
# 登録済みの URL にだけ戻し、それ以外はログイン画面に留まる。
class LogoutsController < ApplicationController
  def show
    reset_session

    client = Doorkeeper::Application.find_by(uid: params[:client_id].to_s)
    return_to = client&.post_logout_redirect_uris&.find { |uri| uri == params[:post_logout_redirect_uri] }

    if return_to
      redirect_to return_to, allow_other_host: true
    else
      redirect_to sign_in_path, notice: "ログアウトしたで"
    end
  end
end
