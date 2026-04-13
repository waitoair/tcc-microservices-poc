# frozen_string_literal: true

STDOUT.sync = true
$stdout.sync = true
$stderr.sync = true

require "time"
require "bunny"
require "json"
require "logger"
require "securerandom"
require "digest"
require_relative "../../config/environment"

LOGGER = Logger.new($stdout)
LOGGER.level = Logger::INFO
LOGGER.formatter = proc do |severity, datetime, _progname, msg|
  "#{datetime.iso8601} #{severity} #{msg}\n"
end

def env_bool(key, default: false)
  v = ENV[key]
  return default if v.nil?
  %w[1 true yes y on].include?(v.to_s.downcase)
end

def env_int(key, default: 0)
  Integer(ENV.fetch(key, default))
rescue ArgumentError
  default
end

def heavy_work(iterations)
  return 0.0 if iterations <= 0

  t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  acc = 0
  iterations.times do |i|
    acc ^= Digest::SHA256.hexdigest("#{i}-#{acc}").bytes.sum
  end
  (Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0) * 1000.0
end

# Aplica regras simples de pontuação de risco sobre os dados de uma despesa.
# Retorna um hash com :score (Float 0..1) e :reasons (Array<String>).
def calculate_risk(expense_data)
  score   = 0.0
  reasons = []

  amount = expense_data["amount_cents"].to_i

  if amount > 100_000
    score  += 0.6
    reasons << "high_amount_over_1000"
  elsif amount > 50_000
    score  += 0.4
    reasons << "high_amount_over_500"
  end

  if expense_data["kind"] == "credit_card"
    score  += 0.2
    reasons << "credit_card_payment"
  end

  { score: [score, 1.0].min.round(2), reasons: reasons }
end

def persist_alert(expense_id:, risk:, event_generated_at:)
  status = risk[:score] >= 0.5 ? "open" : "ignored"

  alert = Alert.create!(
    expense_id:        expense_id.to_s,
    risk_score:        risk[:score],
    reason_codes:      risk[:reasons].join(","),
    status:            status,
    alert_generated_at: event_generated_at
  )

  LOGGER.info("[fraud_worker] alert_saved id=#{alert.id} expense_id=#{expense_id} risk_score=#{risk[:score]} status=#{status} reasons=#{risk[:reasons].join('|')}")
  alert
rescue ActiveRecord::RecordInvalid => e
  LOGGER.error("[fraud_worker] alert_save_failed expense_id=#{expense_id} error=#{e.message}")
  nil
end

LOGGER.info("[fraud_worker] booting...")

rabbitmq_url  = ENV.fetch("RABBITMQ_URL")
exchange_name = ENV.fetch("RABBITMQ_EXCHANGE", "domain_events")
queue_name    = ENV.fetch("RABBITMQ_QUEUE", "fraud_service_queue")

heavy_mode       = env_bool("FRAUD_HEAVY_MODE", default: false)
heavy_iterations = env_int("FRAUD_HEAVY_ITERATIONS", default: 0)

LOGGER.info("[fraud_worker] rabbitmq_url=#{rabbitmq_url.sub(%r{//.*@}, '//***:***@')}")
LOGGER.info("[fraud_worker] exchange=#{exchange_name} queue=#{queue_name}")
LOGGER.info("[fraud_worker] heavy_mode=#{heavy_mode} heavy_iterations=#{heavy_iterations}")

conn = Bunny.new(rabbitmq_url, automatically_recover: true)
conn.start

ch = conn.create_channel
ch.prefetch(10)

exchange = ch.topic(exchange_name, durable: true)
queue    = ch.queue(queue_name, durable: true)

# Assina os dois eventos de domínio relevantes para o serviço de fraude
queue.bind(exchange, routing_key: "audit.batch_ready.v1")
queue.bind(exchange, routing_key: "expense.created.v1")

LOGGER.info("[fraud_worker] subscribed routing_keys=[audit.batch_ready.v1, expense.created.v1]")
LOGGER.info("[fraud_worker] waiting messages...")

queue.subscribe(manual_ack: true, block: true) do |delivery_info, _properties, payload|
  received_at = Time.now
  start_mono  = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  event_id    = nil
  routing_key = delivery_info.routing_key

  begin
    msg = JSON.parse(payload)

    event_id    = msg["event_id"]
    occurred_at = msg["occurred_at"]
    produced_by = msg["producer"]
    event_name  = msg["event_name"]

    latency_ms = nil
    if occurred_at
      begin
        latency_ms = ((received_at - Time.parse(occurred_at)) * 1000.0).round(1)
      rescue ArgumentError
        latency_ms = nil
      end
    end

    LOGGER.info("[fraud_worker] received routing_key=#{routing_key} event_id=#{event_id} event_name=#{event_name} producer=#{produced_by} latency_ms=#{latency_ms}")

    heavy_ms = 0.0
    if heavy_mode && heavy_iterations.positive?
      heavy_ms = heavy_work(heavy_iterations).round(1)
      LOGGER.info("[fraud_worker] heavy_mode=true heavy_iterations=#{heavy_iterations} heavy_ms=#{heavy_ms}")
    end

    alerts_created = 0
    event_time     = occurred_at ? Time.parse(occurred_at) : received_at

    case routing_key
    when "audit.batch_ready.v1"
      expenses = msg.dig("data", "expenses") || []
      LOGGER.info("[fraud_worker] processing_batch count=#{expenses.size} date=#{msg.dig('data', 'date')}")

      expenses.each do |expense|
        risk = calculate_risk(expense)
        persist_alert(
          expense_id:         expense["expense_id"],
          risk:               risk,
          event_generated_at: event_time
        )
        alerts_created += 1
      end

    when "expense.created.v1"
      expense_data = msg["data"] || {}
      risk = calculate_risk(expense_data)
      persist_alert(
        expense_id:         expense_data["expense_id"],
        risk:               risk,
        event_generated_at: event_time
      )
      alerts_created += 1
    end

    consumer_elapsed_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - start_mono) * 1000.0).round(1)
    LOGGER.info("[fraud_worker] processed event_id=#{event_id} routing_key=#{routing_key} alerts_created=#{alerts_created} consumer_elapsed_ms=#{consumer_elapsed_ms}")

    ch.ack(delivery_info.delivery_tag)
  rescue => e
    consumer_elapsed_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - start_mono) * 1000.0).round(1)
    LOGGER.error("[fraud_worker] error event_id=#{event_id} class=#{e.class} msg=#{e.message} consumer_elapsed_ms=#{consumer_elapsed_ms}")
    ch.nack(delivery_info.delivery_tag, false, true)
  end
end
