class User < ApplicationRecord
  has_many :passkeys, dependent: :destroy

  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :email, presence: true, uniqueness: true,
    format: { with: URI::MailTo::EMAIL_REGEXP }

  # パスキーのユーザーハンドル。他のアプリには、変わらないユーザーID（sub）として渡す
  validates :uid, presence: true, uniqueness: true
end
