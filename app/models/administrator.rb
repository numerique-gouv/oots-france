class Administrator < ApplicationRecord
  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :email, presence: true, uniqueness: true

  def self.appoint(email) = find_or_create_by!(email:)

  def self.dismiss(email) = where(email:).destroy_all

  def self.appointed?(email) = email.present? && exists?(email:)
end
