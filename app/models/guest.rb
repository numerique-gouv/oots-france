class Guest < ApplicationRecord
  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :email, presence: true, uniqueness: true

  def self.invite(email) = find_or_create_by!(email:)

  def self.withdraw(email) = where(email:).destroy_all

  def self.invited?(email) = email.present? && exists?(email:)
end
