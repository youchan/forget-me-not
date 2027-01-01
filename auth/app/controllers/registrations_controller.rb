class RegistrationsController < ApplicationController
  before_action :require_sign_up_enabled

  def new
    redirect_to root_path if logged_in?
  end

  # POST /registrations/options
  def options
    email = params[:email].to_s.strip.downcase

    unless email.match?(URI::MailTo::EMAIL_REGEXP)
      return render json: { error: "メールアドレスの形式が正しくないで" }, status: :unprocessable_content
    end

    if User.exists?(email: email)
      return render json: { error: "このメールアドレスはもう登録済みやで" }, status: :unprocessable_content
    end

    # パスキーのユーザーハンドルと、他のアプリに渡すユーザーID（sub）を兼ねる
    uid = WebAuthn.generate_user_id

    create_options = WebAuthn::Credential.options_for_create(
      user: { id: uid, name: email, display_name: email }
    )

    session[:webauthn_registration] = {
      challenge: create_options.challenge,
      email: email,
      uid: uid
    }

    render json: create_options
  end

  # POST /registrations
  def create
    registration = session[:webauthn_registration]

    unless registration
      return render json: { error: "登録セッションが切れてもうた。最初からやり直してや" }, status: :unprocessable_content
    end

    webauthn_credential = WebAuthn::Credential.from_create(credential_params.to_h)

    begin
      webauthn_credential.verify(registration["challenge"])

      user = nil
      ActiveRecord::Base.transaction do
        user = User.create!(email: registration["email"], uid: registration["uid"])
        user.passkeys.create!(
          external_id: webauthn_credential.id,
          public_key: webauthn_credential.public_key,
          sign_count: webauthn_credential.sign_count,
          nickname: params[:nickname].presence || "パスキー"
        )
      end

      render json: { redirect_to: sign_in(user) }
    rescue WebAuthn::Error => e
      render json: { error: "パスキーの登録に失敗したで: #{e.message}" }, status: :unprocessable_content
    rescue ActiveRecord::RecordInvalid => e
      render json: { error: e.record.errors.full_messages.join(", ") }, status: :unprocessable_content
    end
  end

  private

  def credential_params
    params.require(:credential).permit(
      :type, :id, :rawId, :authenticatorAttachment,
      response: [ :attestationObject, :clientDataJSON, transports: [] ]
    )
  end

  def require_sign_up_enabled
    raise ActionController::RoutingError, "Not Found" unless Rails.configuration.x.sign_up_enabled
  end
end
