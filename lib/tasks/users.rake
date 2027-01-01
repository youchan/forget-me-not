namespace :users do
  # 認証サービスを分ける前に、このアプリが持っていたパスキーを引き継ぐためのもの。
  #   bin/rails users:export | (cd auth && bin/rails users:import)
  desc "ユーザーとパスキーを、認証サービスの users:import に渡す JSON で出力する"
  task export: :environment do
    passkeys = User.connection.select_all("SELECT * FROM passkeys").to_a.group_by { |row| row["user_id"] }

    puts JSON.generate(User.order(:id).map { |user|
      {
        uid: user.auth_uid,
        email: user.email,
        passkeys: passkeys.fetch(user.id, []).map { |row| row.slice("external_id", "public_key", "nickname", "sign_count") }
      }
    })
  end
end
