class Expense < ApplicationRecord
  KINDS = %w[pix credit_card debit_card].freeze

  belongs_to :driver
  belongs_to :vehicle
  belongs_to :merchant

  validates :amount_cents, presence: true, numericality: { greater_than: 0 }
  validates :currency, presence: true
  validates :kind, inclusion: { in: KINDS }
  validates :recorded_at, presence: true
end