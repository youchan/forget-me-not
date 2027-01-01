# forget-me-not

自分用のTODOアプリと、そのログインを受け持つ認証サービス。

| 場所 | 役割 | 開発 | 本番 |
| --- | --- | --- | --- |
| `/` | forget-me-not（TODO） | http://localhost:3000 | 127.0.0.1:3001 → `/forget-me-not/` |
| `auth/` | 認証サービス（パスキー） | http://localhost:3002 | 127.0.0.1:3002 → `/auth/` |

ユーザーとパスキーは認証サービスだけが持つ。各アプリは OpenID Connect でログインを任せ、返ってくる変わらないユーザーID（`sub`）で自分のデータと結び付ける。一度ログインすれば、ほかのアプリにはパスキーなしで入れる。

## 開発

```sh
bin/setup --skip-server
bin/dev
```

認証サービスを分ける前の開発用DBを使っているなら、一度だけパスキーを引き継ぐ。

```sh
bin/rails users:export | (cd auth && bin/rails users:import)
```

テストは、ルートと `auth/` のそれぞれで実行する。

```sh
bin/rails test && bin/rubocop && bin/brakeman --no-pager
```

## 本番

`compose.yaml` で両方のコンテナを起動する。更新は次のとおり。

```sh
git pull
docker compose up -d --build
```

バックアップするのは `storage/production.sqlite3`、`auth/storage/production.sqlite3`、`auth/storage/oidc_signing_key.pem`。

### 設定

`auth/.env.production`

```sh
SECRET_KEY_BASE=   # openssl rand -hex 64 で作る。forget-me-not とは別の値にする
AUTH_URL=https://sweet-programming.net/auth
```

`.env.production`（`SECRET_KEY_BASE`、`ADDITIONAL_HOST`、`RELATIVE_URL_ROOT` に加えて）

```sh
AUTH_URL=https://sweet-programming.net/auth
OIDC_CLIENT_ID=      # 下の clients:create で発行する
OIDC_CLIENT_SECRET=
```

どちらも `chmod 600` にする。値を引用符で囲んだり、行末にコメントを付けたりしない。

新規登録は閉じてある。ユーザーを増やすときだけ、`auth/.env.production` に `ALLOW_SIGN_UP=true` を足して `docker compose up -d auth` し、登録が済んだら戻す。

### コンテナ1つの構成から切り替える（初回だけ）

途中までは今のアプリが動いたままで、使えないのは手順4の間だけ。

1. 戻せるように今のイメージを残し、DBをバックアップしてから、ビルドする。

   ```sh
   docker tag forget-me-not:latest forget-me-not:previous
   sqlite3 storage/production.sqlite3 ".backup '$HOME/backups/forget-me-not-before-auth.sqlite3'"
   git pull
   docker compose build
   ```

2. `auth/.env.production` を作って認証サービスを起動し、forget-me-not を登録する。表示された2行と `AUTH_URL` を `.env.production` に足す。

   ```sh
   docker compose up -d auth
   docker compose exec \
     -e NAME=forget-me-not \
     -e REDIRECT_URI=https://sweet-programming.net/forget-me-not/auth/sso/callback \
     -e POST_LOGOUT_REDIRECT_URI=https://sweet-programming.net/forget-me-not/sign_in \
     auth bin/rails clients:create
   ```

3. nginx の `location ^~ /forget-me-not/` を写して `/auth/` 用を足し、`sudo nginx -t && sudo systemctl reload nginx` する。変えるのは次の3か所。

   ```nginx
   location ^~ /auth/ {
     proxy_pass http://127.0.0.1:3002/;
     proxy_set_header X-Forwarded-Prefix /auth;
     # ほかの proxy_set_header（Host など）は /forget-me-not/ と同じ
   }
   ```

4. コンテナを入れ替え、ユーザーとパスキーを認証サービスに移す。移行は何度実行してもよい。

   ```sh
   docker rm -f forget-me-not
   docker compose up -d
   docker compose exec -T forget-me-not bin/rails users:export | docker compose exec -T auth bin/rails users:import
   ```

   ドメインが同じなので、今のパスキーがそのまま使える。一度ログインし直しになる。

戻すときは、`docker compose down` してから、`forget-me-not:previous` を以前の `docker run` で起動する。forget-me-not のDBの構造は変わっていないので、そのまま動く。

## ほかのアプリをつなぐ

1. 認証サービスにアプリを登録する。

   ```sh
   docker compose exec -e NAME=アプリ名 -e REDIRECT_URI=https://…/callback auth bin/rails clients:create
   ```

   ログアウト後に戻すURLがあれば `-e POST_LOGOUT_REDIRECT_URI=` も付ける。`clients:list` で一覧、`clients:delete`（`-e CLIENT_ID=`）で削除。

2. アプリ側の OpenID Connect ライブラリに、次を設定する。

   - issuer: `https://sweet-programming.net/auth`（各URLは `/.well-known/openid-configuration` から読める）
   - scope: `openid email`
   - Authorization Code Flow、PKCE（S256）、上で発行したIDとシークレット

Rails なら `config/initializers/omniauth.rb` と `app/controllers/sessions_controller.rb` が見本になる。アプリは別のドメインにあってもよい。アカウントを持つ人は全員どのアプリにも入れるので、絞りたいときはアプリ側で `sub` を確かめる。
