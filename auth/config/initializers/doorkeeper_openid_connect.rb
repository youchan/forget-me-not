Doorkeeper::OpenidConnect.configure do
  issuer { Rails.configuration.x.public_url }

  # 起動時やアセットのビルド時には鍵を作らず、初めて使うときに読む
  signing_key { SigningKey.pem }

  subject_types_supported [ :public ]
  subject { |user| user.uid }

  resource_owner_from_access_token { |access_token| User.find_by(id: access_token.resource_owner_id) }

  auth_time_from_session { |session, _request| session[:auth_time] }

  reauthenticate_resource_owner do |_user, return_to|
    reset_session
    session[:return_to] = return_to
    redirect_to sign_in_path
  end

  end_session_endpoint { logout_url }

  claims do
    normal_claim(:email, scope: :email, response: %i[id_token user_info]) { |user| user.email }
  end
end
