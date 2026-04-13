# frozen_string_literal: true

require "digest"

module Audit
  class DispatchD1Job < ApplicationJob
    queue_as :audit

    def perform(date = Date.yesterday)
      ActiveRecord::Base.uncached do
        started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)

        range = date.beginning_of_day..date.end_of_day
        expenses_scope = Expense.where(recorded_at: range)

        # ⚠️ conta UMA vez só
        count = expenses_scope.count

        heavy = ENV["AUDIT_HEAVY_MODE"] == "true"
        heavy_iterations = (ENV["AUDIT_HEAVY_ITERATIONS"] || "2000").to_i

        if heavy
          heavy_started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

          digest = +""
          expenses_scope.limit(500)
                        .pluck(:id, :amount_cents, :kind, :currency, :recorded_at)
                        .each { |row| digest << row.join("-") }

          heavy_iterations.times do
            digest = Digest::SHA256.hexdigest(digest)
          end

          # carga adicional simulando regras / joins extras
          expenses_scope.limit(500).pluck(:driver_id).uniq.each do |driver_id|
            Driver.where(id: driver_id).pluck(:name)
          end

          heavy_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - heavy_started) * 1000).round(1)
          puts "[audit] heavy_mode=true heavy_iterations=#{heavy_iterations} heavy_ms=#{heavy_ms}"
        end

        payload = {
          event_name: "audit_batch_ready",
          event_version: 1,
          event_id: SecureRandom.uuid,
          occurred_at: Time.zone.now.iso8601,
          producer: "monolith",
          data: {
            date: date.iso8601,
            count: count,
            expenses: expenses_scope.limit(500).map do |e|
              {
                expense_id: e.id,
                driver_id: e.driver_id,
                vehicle_id: e.vehicle_id,
                merchant_id: e.merchant_id,
                kind: e.kind,
                amount_cents: e.amount_cents,
                currency: e.currency,
                recorded_at: e.recorded_at&.iso8601
              }
            end
          }
        }

        payload_bytes = payload.to_json.bytesize

        Events::Publisher.new.tap do |publisher|
          publisher.publish(
            routing_key: "audit.batch_ready.v1",
            payload: payload
          )
          publisher.close
        end

        elapsed_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at) * 1000).round(1)

        log_line = "[audit] dispatched D+1 batch date=#{date} count=#{count} payload_bytes=#{payload_bytes} elapsed_ms=#{elapsed_ms}"
        Rails.logger.info(log_line)
        puts(log_line)
      end
    end
  end
end
