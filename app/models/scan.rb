class Scan < ApplicationRecord
  STALE_AFTER = 20.minutes

  scope :successful, -> { where(error: nil) }

  def self.last_success = successful.order(:created_at).last

  # Sem varredura recente, "livre" não é confiável.
  def self.stale?
    last = last_success
    last.nil? || last.created_at < STALE_AFTER.ago
  end
end
