namespace :api_tokens do
  desc "APIトークンを発行する（NAME=用途。ユーザーが複数いるなら EMAIL= も）"
  task create: :environment do
    users = ENV["EMAIL"].present? ? User.where(email: ENV["EMAIL"].strip.downcase) : User.all
    abort "ユーザーが見つからんかったで" if users.none?
    abort "ユーザーが複数おるから EMAIL= で指定してや" if users.many?

    api_token = users.first.api_tokens.create!(name: ENV["NAME"].presence || "Claude Code")
    puts "ID #{api_token.id}「#{api_token.name}」を発行したで。トークンはこの一度しか表示せえへん:"
    puts api_token.token
  end

  desc "APIトークンの一覧を表示する"
  task list: :environment do
    ApiToken.order(:id).each do |t|
      puts [ t.id, t.name, "発行 #{t.created_at.to_fs(:db)}", "最終使用 #{t.last_used_at&.to_fs(:db) || "なし"}" ].join("\t")
    end
  end

  desc "APIトークンを無効にする（ID=）"
  task revoke: :environment do
    api_token = ApiToken.find_by(id: ENV["ID"])
    abort "そのIDのトークンは見つからんかったで" unless api_token
    api_token.destroy!
    puts "ID #{api_token.id}「#{api_token.name}」を無効にしたで"
  end
end
