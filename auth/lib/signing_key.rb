# 他のアプリに渡すIDトークンへの署名に使う RSA 秘密鍵。
# 初めて使うときに作り、DB と同じ storage/ に置く（コンテナを作り直しても残る）。
module SigningKey
  def self.path
    Rails.root.join("storage", Rails.env.production? ? "oidc_signing_key.pem" : "oidc_signing_key.#{Rails.env}.pem")
  end

  def self.pem
    File.open(path, File::RDWR | File::CREAT, 0o600) do |file|
      file.flock(File::LOCK_EX)
      pem = file.read
      next pem if pem.present?

      OpenSSL::PKey::RSA.new(2048).to_pem.tap { |generated| file.write(generated) }
    end
  end
end
