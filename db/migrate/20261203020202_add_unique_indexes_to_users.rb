# frozen_string_literal: true

# Back the User uniqueness validations with database constraints so concurrent
# sign-ups cannot create duplicates. Email is indexed case-insensitively to
# match `uniqueness: { case_sensitive: false }`.
class AddUniqueIndexesToUsers < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :users, 'lower(email)', unique: true, name: 'index_users_on_lower_email', algorithm: :concurrently
    add_index :users, :username, unique: true, algorithm: :concurrently
  end
end
