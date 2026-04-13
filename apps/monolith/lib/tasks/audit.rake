# frozen_string_literal: true

namespace :audit do
  desc "Dispara o batch de auditoria D+1 para ontem (uso em experimentos)"
  task dispatch: :environment do
    puts "[audit:dispatch] Disparando batch para #{Date.yesterday}..."
    Audit::DispatchD1Job.perform_now(Date.yesterday)
    puts "[audit:dispatch] Concluído."
  end

  desc "Dispara o batch de auditoria para hoje (uso em experimentos)"
  task dispatch_today: :environment do
    puts "[audit:dispatch_today] Disparando batch para #{Date.today}..."
    Audit::DispatchD1Job.perform_now(Date.today)
    puts "[audit:dispatch_today] Concluído."
  end
end

namespace :data do
  desc "Gera 1500 despesas de amostra distribuídas nos últimos 7 dias"
  task generate: :environment do
    puts "[data:generate] Iniciando geração de massa de dados..."
    load Rails.root.join("lib/tasks/generate_expenses.rb")
  end
end
