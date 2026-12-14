class EventsController < ApplicationController
  include Pagy::Method

  allow_unauthenticated_access only: [ :index, :show ]
  before_action :set_event, only: [ :show, :edit, :update, :destroy, :publish, :unpublish ]
  before_action :require_editable, only: [ :edit, :update, :destroy ]
  before_action :require_publishable, only: [ :publish, :unpublish ]

  def index
    scope = if authenticated?
      # Show published events + user's own drafts + all drafts for editors
      if Current.user.can_edit?
        Event.all
      else
        Event.where(published: true).or(Event.where(user: Current.user))
      end
    else
      Event.published
    end

    scope = scope.with_attached_image
    if Flipper.enabled?(:f269_events_upcoming_first, Current.user)
      @upcoming_pagy, @upcoming_events = pagy(scope.upcoming, limit: 10, page_key: "upcoming_page", fragment: "#upcoming-events")
      @pagy, @events = pagy(scope.past, limit: 5, fragment: "#past-events")
      render :index_upcoming_first
    else
      @pagy, @events = pagy(scope.order(starts_at: :desc), limit: 5)
    end
  end

  def show
    unless @event.published? || can_view_draft?(@event)
      redirect_to events_path, alert: "Event not found." and return
    end

    @event.ensure_qr_code(event_url(@event))
  end

  def new
    @event = Event.new(starts_at: Time.current.noon)
  end

  def create
    @event = Current.user.events.build(event_params_with_cents)
    if @event.save
      redirect_to @event, notice: "Event created. It will be visible after an admin publishes it."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    # Viewers can't change published status or reassign ownership
    filtered_params = event_params
    unless Current.user.can_edit?
      filtered_params = filtered_params.except(:published, :user_id)
    end

    filtered_params = convert_price_to_cents(filtered_params)

    if @event.update(filtered_params)
      redirect_to @event, notice: "Event updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @event.destroy
    redirect_to events_path, notice: "Event deleted."
  end

  def publish
    @event.update!(published: true)
    redirect_to @event, notice: "Event published."
  end

  def unpublish
    @event.update!(published: false)
    redirect_to @event, notice: "Event unpublished."
  end

  private

  def set_event
    @event = Event.find(params[:id])
  end

  def event_params
    params.require(:event).permit(
      :title, :starts_at, :ends_at, :doors_at, :description, :rich_description, :bio,
      :links, :ticket_price_cents, :ticket_url, :capacity,
      :ticketing_enabled, :tickets_available_from,
      :venue_name, :venue_address, :published, :image, :user_id
    )
  end

  def event_params_with_cents
    convert_price_to_cents(event_params)
  end

  def convert_price_to_cents(attrs)
    euros_str = params.dig(:event, :ticket_price_cents_euros)
    return attrs unless params.dig(:event)&.key?("ticket_price_cents_euros")
    cents = euros_str.present? ? (euros_str.to_d * 100).to_i : nil
    attrs.merge(ticket_price_cents: cents)
  end

  def can_view_draft?(event)
    authenticated? && (event.user == Current.user || Current.user.can_edit?)
  end

  def require_editable
    unless @event.editable_by?(Current.user)
      redirect_to root_path, alert: "You don't have permission to do that."
    end
  end

  def require_publishable
    unless @event.publishable_by?(Current.user)
      redirect_to root_path, alert: "You don't have permission to do that."
    end
  end
end
