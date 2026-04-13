class Alert < ApplicationRecord
  STATUSES = %w[open ignored].freeze

  validates :expense_id,  presence: true
  validates :risk_score,  presence: true,
                          numericality: { greater_than_or_equal_to: 0.0, less_than_or_equal_to: 1.0 }
  validates :status,      inclusion: { in: STATUSES }
end
