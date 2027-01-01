# ログインの本人確認は認証サービス（auth/）が行い、ここには TODO の持ち主としての情報だけを置く。
class User < ApplicationRecord
  # 認証サービスが渡すユーザーID（sub）。認証サービスを分ける前のパスキー用の ID を
  # そのまま引き継いでいるので、列名は webauthn_id のまま
  alias_attribute :auth_uid, :webauthn_id

  has_many :tasks, dependent: :destroy
  has_many :categories, dependent: :destroy
  has_many :tags, dependent: :destroy
  has_many :api_tokens, dependent: :destroy

  after_create :create_default_category

  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :email, presence: true, uniqueness: true,
    format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :auth_uid, presence: true, uniqueness: true

  # 認証サービスから戻ってきた人に対応するユーザー。初めてなら作る。
  # 突き合わせは uid だけで行う（メールアドレスは変わりうるので、最新のものに合わせる）
  def self.from_auth(uid:, email:)
    find_or_initialize_by(auth_uid: uid).tap { |user| user.update!(email: email) }
  end

  # タスクは必ずどこかのカテゴリに入る。選ばなかった／カテゴリを削除された
  # タスクの行き先として、ユーザーごとに常に1つ存在させる
  def default_category
    categories.find_by(is_default: true) || categories.create!(name: "default", is_default: true)
  end

  private

  def create_default_category
    categories.create!(name: "default", is_default: true)
  end
end
