class CreateAlerts < ActiveRecord::Migration[8.0]
  def change
    create_table :alerts do |t|
      t.string :expense_id
      t.float :risk_score
      t.text :reason_codes
      t.string :status
      t.datetime :alert_generated_at

      t.timestamps
    end
  end
end
