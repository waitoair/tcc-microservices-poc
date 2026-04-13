# frozen_string_literal: true

namespace :metrics do
  desc "Exibe relatório de métricas do fraud_service para o experimento do TCC"
  task report: :environment do
    puts ""
    puts "=" * 50
    puts "  FRAUD SERVICE — MÉTRICAS DO EXPERIMENTO"
    puts "=" * 50

    total     = Alert.count
    open_c    = Alert.where(status: "open").count
    ignored_c = Alert.where(status: "ignored").count
    avg_score = Alert.average(:risk_score)&.round(3) || 0.0
    max_score = Alert.maximum(:risk_score)&.round(3) || 0.0
    min_score = Alert.minimum(:risk_score)&.round(3) || 0.0

    puts ""
    puts "--- Totais ---"
    puts "  Total de alertas gerados : #{total}"
    puts "  Alertas abertos (open)   : #{open_c}"
    puts "  Alertas ignorados        : #{ignored_c}"
    puts ""
    puts "--- Pontuação de Risco ---"
    puts "  Score médio              : #{avg_score}"
    puts "  Score máximo             : #{max_score}"
    puts "  Score mínimo             : #{min_score}"

    puts ""
    puts "--- Distribuição por Faixa de Risco ---"
    {
      "Baixo  (0.0 – 0.29)"  => Alert.where(risk_score: 0.0..0.29).count,
      "Médio  (0.30 – 0.59)" => Alert.where(risk_score: 0.30..0.59).count,
      "Alto   (0.60 – 1.0)"  => Alert.where(risk_score: 0.60..1.0).count
    }.each do |label, count|
      puts "  #{label} : #{count}"
    end

    puts ""
    puts "--- Distribuição por Motivo (reason_codes) ---"
    reason_counts = Hash.new(0)
    Alert.pluck(:reason_codes).each do |codes|
      next if codes.nil? || codes.empty?
      codes.split(",").each { |r| reason_counts[r.strip] += 1 }
    end
    if reason_counts.empty?
      puts "  (nenhum motivo registrado)"
    else
      reason_counts.sort_by { |_, v| -v }.each do |reason, count|
        puts "  #{reason.ljust(35)} : #{count}"
      end
    end

    puts ""
    puts "--- Alertas por Período (últimos 7 dias) ---"
    7.downto(0) do |days_ago|
      day   = days_ago.days.ago.to_date
      count = Alert.where(alert_generated_at: day.beginning_of_day..day.end_of_day).count
      bar   = "#" * [count, 40].min
      puts "  #{day} | #{bar} #{count}"
    end

    puts ""
    puts "=" * 50
    puts "  Banco: #{ActiveRecord::Base.connection.current_database}"
    puts "  Gerado em: #{Time.now.iso8601}"
    puts "=" * 50
    puts ""
  end
end
