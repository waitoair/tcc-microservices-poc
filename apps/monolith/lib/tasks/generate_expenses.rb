# frozen_string_literal: true

puts "== Gerando massa de despesas =="

drivers   = Driver.all.to_a
vehicles  = Vehicle.all.to_a
merchants = Merchant.all.to_a

raise "Drivers/vehicles/merchants não encontrados" if drivers.empty? || vehicles.empty? || merchants.empty?

kinds = %w[pix credit_card debit_card]
currency = "BRL"

TOTAL = 1500
DAYS_BACK = 7

start_time = Time.zone.now

TOTAL.times do |i|
  occurred_at = rand(DAYS_BACK.days).seconds.ago
  recorded_at = occurred_at + rand(2..180).minutes

  Expense.create!(
    driver: drivers.sample,
    vehicle: vehicles.sample,
    merchant: merchants.sample,
    kind: kinds.sample,
    amount_cents: rand(500..120_000), # até R$1200
    currency: currency,
    expense_occurred_at: occurred_at,
    recorded_at: recorded_at
  )

  if (i + 1) % 100 == 0
    puts "→ #{i + 1} despesas criadas"
  end
end

elapsed = Time.zone.now - start_time

puts "== Massa gerada com sucesso =="
puts "Total atual de despesas: #{Expense.count}"
puts "Tempo gasto: #{elapsed.round(2)}s"
