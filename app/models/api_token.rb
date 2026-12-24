# Claude Code などブラウザ以外から API を呼ぶためのトークン。いまは読み取り専用の API（/api）だけで使う。
#
# 生のトークンは発行時に一度だけ表示し、DB にはダイジェストしか残さない。
# 十分に長い乱数なので、パスワードと違ってソルトや低速ハッシュは要らない。
class ApiToken < ApplicationRecord
  PREFIX = "fmn_"
  LAST_USED_PRECISION = 1.minute

  belongs_to :user

  # 発行した直後のインスタンスだけが持つ生のトークン
  attr_reader :token

  validates :name, presence: true

  before_validation :generate_token, on: :create

  def self.authenticate(token)
    return if token.blank?
    find_by(token_digest: digest(token))
  end

  def self.digest(token)
    OpenSSL::Digest::SHA256.hexdigest(token)
  end

  # リクエストのたびに書き込まないよう、間隔を空けて記録する
  def touch_last_used
    return if last_used_at&.after?(LAST_USED_PRECISION.ago)
    update_column(:last_used_at, Time.current)
  end

  private

  def generate_token
    @token = PREFIX + SecureRandom.urlsafe_base64(32)
    self.token_digest = self.class.digest(@token)
  end
end
