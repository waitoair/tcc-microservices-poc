class CreateExpenses < ActiveRecord::Migration[8.0]
  def change
    create_table :expenses do |t|
      t.references :driver, null: false, foreign_key: true
      t.references :vehicle, null: false, foreign_key: true
      t.references :merchant, null: false, foreign_key: true
      t.string :kind
      t.integer :amount_cents
      t.string :currency
      t.datetime :expense_occurred_at
      t.datetime :recorded_at

      t.timestamps
    end
  end
end
