require "test_helper"

class EventTicketsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @event = events(:ticketed_event)
    @event_no_ticketing = events(:published_event)
  end

  # new

  test "new shows ticket purchase form for ticketed event" do
    get new_event_tickets_path(@event)
    assert_response :success
    assert_match "Buy Tickets", response.body
  end

  test "new redirects when ticketing is not enabled" do
    get new_event_tickets_path(@event_no_ticketing)
    assert_redirected_to event_path(@event_no_ticketing)
  end

  test "new redirects when event is sold out" do
    @event.update!(capacity: 1)
    get new_event_tickets_path(@event)
    assert_redirected_to event_path(@event)
  end

  # create_checkout

  test "create_checkout creates a pending ticket and returns checkout_id" do
    stub_request(:post, SumupCheckoutService::CHECKOUT_URL)
      .to_return(
        status: 200,
        body: { "id" => "checkout-ticket-new" }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    assert_difference "Ticket.count", 1 do
      post create_checkout_event_tickets_path(@event),
        params: { buyer_name: "Test Person", buyer_email: "test@example.com", quantity: 2 },
        as: :json
    end

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal "checkout-ticket-new", json["checkout_id"]

    ticket = Ticket.last
    assert ticket.pending?
    assert_equal "Test Person", ticket.buyer_name
    assert_equal "test@example.com", ticket.buyer_email
    assert_equal 2, ticket.quantity
    assert_equal 2000, ticket.amount_cents
    assert_equal "checkout-ticket-new", ticket.sumup_checkout_id
  end

  test "create_checkout rejects invalid quantity" do
    post create_checkout_event_tickets_path(@event),
      params: { buyer_name: "Test", buyer_email: "test@example.com", quantity: 0 },
      as: :json

    assert_response :unprocessable_entity
    json = JSON.parse(response.body)
    assert json["error"].present?
  end

  test "create_checkout rejects missing buyer_name" do
    post create_checkout_event_tickets_path(@event),
      params: { buyer_email: "test@example.com", quantity: 1 },
      as: :json

    assert_response :unprocessable_entity
  end

  test "create_checkout rejects when event has no ticketing" do
    post create_checkout_event_tickets_path(@event_no_ticketing),
      params: { buyer_name: "Test", buyer_email: "test@example.com", quantity: 1 },
      as: :json

    assert_response :unprocessable_entity
  end

  test "create_checkout rejects quantity exceeding remaining capacity" do
    @event.update!(capacity: 2)

    post create_checkout_event_tickets_path(@event),
      params: { buyer_name: "Test", buyer_email: "test@example.com", quantity: 5 },
      as: :json

    assert_response :unprocessable_entity
    json = JSON.parse(response.body)
    assert_match /ticket/, json["error"].downcase
  end

  # complete

  test "complete with PAID status marks ticket as paid, sends email, and redirects to receipt" do
    ticket = tickets(:pending_ticket)

    stub_request(:get, "#{SumupCheckoutService::CHECKOUT_URL}/#{ticket.sumup_checkout_id}")
      .to_return(
        status: 200,
        body: { "status" => "PAID", "transaction_id" => "txn-new" }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    assert_emails 1 do
      get complete_event_tickets_path(@event, checkout_id: ticket.sumup_checkout_id)
    end

    assert_redirected_to receipt_event_tickets_path(@event, checkout_id: ticket.sumup_checkout_id)
    assert ticket.reload.paid?
    assert_equal "txn-new", ticket.reload.sumup_transaction_id
  end

  # receipt

  test "receipt shows confirmation for a paid ticket" do
    ticket = tickets(:paid_ticket)
    get receipt_event_tickets_path(@event, checkout_id: ticket.sumup_checkout_id)
    assert_response :success
    assert_match ticket.buyer_name, response.body
    assert_match @event.title, response.body
  end

  test "receipt shows confirmation for a paid ticket with the paid-only receipt flag on" do
    Flipper.enable(:f272_receipt_paid_only)
    ticket = tickets(:paid_ticket)
    get receipt_event_tickets_path(@event, checkout_id: ticket.sumup_checkout_id)
    assert_response :success
    assert_match "Payment confirmed", response.body
    assert_match ticket.buyer_name, response.body
  end

  test "receipt redirects a pending ticket to the event with the paid-only receipt flag on" do
    Flipper.enable(:f272_receipt_paid_only)
    ticket = tickets(:pending_ticket)
    get receipt_event_tickets_path(@event, checkout_id: ticket.sumup_checkout_id)
    assert_redirected_to event_path(@event)
    assert_equal "Payment was not completed. Please try again.", flash[:alert]
  end

  test "receipt redirects a failed ticket to the event with the paid-only receipt flag on" do
    Flipper.enable(:f272_receipt_paid_only)
    ticket = tickets(:pending_ticket)
    ticket.failed!
    get receipt_event_tickets_path(@event, checkout_id: ticket.sumup_checkout_id)
    assert_redirected_to event_path(@event)
    assert_equal "Payment was not completed. Please try again.", flash[:alert]
  end

  test "receipt still renders a pending ticket with the paid-only receipt flag off" do
    ticket = tickets(:pending_ticket)
    get receipt_event_tickets_path(@event, checkout_id: ticket.sumup_checkout_id)
    assert_response :success
    assert_match "Payment confirmed", response.body
    assert_match ticket.buyer_name, response.body
  end

  test "receipt redirects a reserved door booking to the event with the paid-only receipt flag on" do
    Flipper.enable(:f272_receipt_paid_only)
    ticket = tickets(:pending_ticket)
    ticket.update!(status: :reserved)
    get receipt_event_tickets_path(@event, checkout_id: ticket.sumup_checkout_id)
    assert_redirected_to event_path(@event)
  end

  test "receipt without a checkout_id does not show a door booking, which has none" do
    door_booking = @event.build_door_booking(buyer_name: "Door Booker", buyer_email: "door@example.com", quantity: 1)
    door_booking.save!

    get receipt_event_tickets_path(@event)
    assert_redirected_to event_path(@event)

    get receipt_event_tickets_path(@event, checkout_id: "")
    assert_redirected_to event_path(@event)
  end

  test "receipt leaves out the venue with the flag off" do
    @event.update!(venue_name: "The Back Room", venue_address: "1 Main Street, Ballina")

    get receipt_event_tickets_path(@event, checkout_id: tickets(:paid_ticket).sumup_checkout_id)

    assert_select "td", text: "Venue", count: 0
    assert_not_includes response.body, "The Back Room"
  end

  test "receipt shows the venue name and address with the flag on" do
    Flipper.enable(:f271_event_venue)
    @event.update!(venue_name: "The Back Room", venue_address: "1 Main Street, Ballina")

    get receipt_event_tickets_path(@event, checkout_id: tickets(:paid_ticket).sumup_checkout_id)

    assert_select "tr", text: /Venue/ do
      assert_select "td", text: /The Back Room/
      assert_select "td", text: /1 Main Street, Ballina/
    end
  end

  test "receipt has no venue row when none is set with the flag on" do
    Flipper.enable(:f271_event_venue)

    get receipt_event_tickets_path(@event, checkout_id: tickets(:paid_ticket).sumup_checkout_id)

    assert_select "td", text: "Venue", count: 0
  end

  test "receipt redirects to event for unknown checkout_id" do
    get receipt_event_tickets_path(@event, checkout_id: "unknown")
    assert_redirected_to event_path(@event)
  end

  test "complete with failed payment marks ticket as failed" do
    ticket = tickets(:pending_ticket)

    stub_request(:get, "#{SumupCheckoutService::CHECKOUT_URL}/#{ticket.sumup_checkout_id}")
      .to_return(
        status: 200,
        body: { "status" => "FAILED" }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    get complete_event_tickets_path(@event, checkout_id: ticket.sumup_checkout_id)

    assert_redirected_to event_path(@event)
    assert flash[:alert].present?
    assert ticket.reload.failed?
  end

  test "complete with no checkout_id redirects to event" do
    get complete_event_tickets_path(@event)
    assert_redirected_to event_path(@event)
  end
end
