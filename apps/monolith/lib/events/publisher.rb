# frozen_string_literal: true

require "bunny"
require "json"
require "securerandom"
require "time"

module Events
  class Publisher
    EXCHANGE = "domain_events"

    def initialize(rabbitmq_url: ENV.fetch("RABBITMQ_URL"))
      @conn = Bunny.new(rabbitmq_url)
      @conn.start
      @ch = @conn.create_channel
      @exchange = @ch.topic(EXCHANGE, durable: true)
    end

    def publish(routing_key:, payload:)
      @exchange.publish(payload.to_json, routing_key: routing_key, persistent: true)
    end

    def close
      @conn.close
    end
  end
end
