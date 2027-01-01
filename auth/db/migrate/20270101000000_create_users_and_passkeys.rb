class CreateUsersAndPasskeys < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.string :email, null: false, index: { unique: true }
      t.string :uid, null: false, index: { unique: true }
      t.timestamps
    end

    create_table :passkeys do |t|
      t.references :user, null: false, foreign_key: true
      t.string :external_id, null: false, index: { unique: true }
      t.string :public_key, null: false
      t.string :nickname
      t.integer :sign_count, null: false, default: 0
      t.timestamps
    end
  end
end
