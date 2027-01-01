namespace :clients do
  desc "ログインを使うアプリを登録する（NAME= REDIRECT_URI= 任意で POST_LOGOUT_REDIRECT_URI=）"
  task create: :environment do
    client = Doorkeeper::Application.new(
      name: ENV["NAME"],
      redirect_uri: ENV["REDIRECT_URI"],
      scopes: "openid email"
    )
    client.post_logout_redirect_uris = ENV["POST_LOGOUT_REDIRECT_URI"] if ENV["POST_LOGOUT_REDIRECT_URI"].present?
    abort client.errors.full_messages.join("\n") unless client.save

    puts "「#{client.name}」を登録したで。シークレットはこの一度しか表示せえへん:"
    puts "OIDC_CLIENT_ID=#{client.uid}"
    puts "OIDC_CLIENT_SECRET=#{client.plaintext_secret}"
  end

  desc "登録したアプリの一覧を表示する"
  task list: :environment do
    Doorkeeper::Application.order(:id).each do |client|
      puts [ client.uid, client.name, client.redirect_uri.split.join(" ") ].join("\t")
    end
  end

  desc "アプリの登録を消す（CLIENT_ID=）"
  task delete: :environment do
    client = Doorkeeper::Application.find_by(uid: ENV["CLIENT_ID"].to_s)
    abort "そのIDのアプリは見つからんかったで" unless client
    client.destroy!
    puts "「#{client.name}」の登録を消したで"
  end
end
