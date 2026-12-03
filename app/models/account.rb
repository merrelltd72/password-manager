# frozen_string_literal: true

class Account < ApplicationRecord
  belongs_to :user
  belongs_to :category

  has_many :password_reminders, dependent: :destroy

  encrypts :password
end
