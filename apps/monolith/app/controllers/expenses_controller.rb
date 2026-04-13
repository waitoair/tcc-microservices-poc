# frozen_string_literal: true

class ExpensesController < ApplicationController
  protect_from_forgery with: :null_session, if: -> { request.format.json? }

  def create
    expense = Expense.create!(expense_params.merge(recorded_at: Time.current))

    publisher = Events::Publisher.new
    publisher.publish(
      routing_key: "expense.created.v1",
      payload: {
        event_name: "expense_created",
        event_version: 1,
        event_id: SecureRandom.uuid,
        correlation_id: SecureRandom.uuid,
        occurred_at: Time.current.iso8601,
        producer: "monolith",
        data: {
          expense_id: expense.id,
          driver_id: expense.driver_id,
          vehicle_id: expense.vehicle_id,
          merchant_id: expense.merchant_id,
          type: expense.kind,
          amount_cents: expense.amount_cents,
          currency: expense.currency,
          expense_occurred_at: expense.expense_occurred_at&.iso8601,
          expense_recorded_at: expense.recorded_at&.iso8601,
          metadata: {}
        }
      }
    )
    publisher.close

    render json: { id: expense.id }, status: :created
  end

  private

  def expense_params
    params.require(:expense).permit(
      :driver_id,
      :vehicle_id,
      :merchant_id,
      :kind,
      :amount_cents,
      :currency,
      :expense_occurred_at
    )
  end
end
