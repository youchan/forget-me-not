namespace :users do
  desc "forget-me-not の users:export が出したユーザーとパスキーを、標準入力から取り込む"
  task import: :environment do
    # 本番ではログも標準出力に出るので、最後の行だけを JSON として読む
    users = JSON.parse($stdin.readlines.last.to_s)

    ActiveRecord::Base.transaction do
      users.each do |attributes|
        user = User.find_or_initialize_by(uid: attributes.fetch("uid"))
        user.update!(email: attributes.fetch("email"))

        attributes.fetch("passkeys").each do |passkey|
          # 取り込み直しても、こちらで進んだ sign_count は巻き戻さない
          user.passkeys.create_with(passkey).find_or_create_by!(external_id: passkey.fetch("external_id"))
        end
      end
    end

    puts "ユーザー #{User.count}人、パスキー #{Passkey.count}個になったで"
  end
end
