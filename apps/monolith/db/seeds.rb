# This file should ensure the existence of records required to run the application in every environment (production,
# development, test). The code here should be idempotent so that it can be executed at any point in every environment.
# The data can then be loaded with the bin/rails db:seed command (or created alongside the database with db:setup).
#
# Example:
#
#   ["Action", "Comedy", "Drama", "Horror"].each do |genre_name|
#     MovieGenre.find_or_create_by!(name: genre_name)
#   end


# frozen_string_literal: true

puts "== Limpando dados =="
Expense.delete_all
Driver.delete_all
Vehicle.delete_all
Merchant.delete_all

puts "== Criando drivers =="
drivers = 5.times.map { |i| Driver.create!(name: "Driver #{i + 1}") }

puts "== Criando vehicles =="
vehicles = 5.times.map { |i| Vehicle.create!(plate: "ABC#{100 + i}") }

puts "== Criando merchants =="
merchants = [
  { name: "Posto Shell", category: "fuel" },
  { name: "Posto Ipiranga", category: "fuel" },
  { name: "Oficina Central", category: "maintenance" },
  { name: "Restaurante Estrada", category: "food" }
].map { |attrs| Merchant.create!(attrs) }

puts "== Criando expenses =="
kinds = %w[pix credit_card debit_card]
currency = "BRL"

# Distribui despesas nos últimos 3 dias
50.times do
  occurred_at = rand(3.days).seconds.ago
  recorded_at = occurred_at + rand(5..120).minutes # registrado depois de ocorrer

  Expense.create!(
    driver: drivers.sample,
    vehicle: vehicles.sample,
    merchant: merchants.sample,
    kind: kinds.sample,
    amount_cents: rand(500..50_000),
    currency: currency,
    expense_occurred_at: occurred_at,
    recorded_at: recorded_at
  )
end

puts "== Seeds finalizados =="
puts "Drivers: #{Driver.count}"
puts "Vehicles: #{Vehicle.count}"
puts "Merchants: #{Merchant.count}"
puts "Expenses: #{Expense.count}"
puts "Sample expense: #{Expense.order(:id).last.attributes.slice('kind','amount_cents','currency','expense_occurred_at','recorded_at')}"
