class DashboardController < ApplicationController
  def index
    @user = Current.user
    @profile = @user.profile

    # Profile completeness check
    @profile_complete = @profile&.bio.present? && @profile&.visible?

    # Membership status
    @membership = @user.memberships.order(starts_on: :desc).first
    @has_active_membership = @user.has_active_membership?

    # Member's own activity (only load if they have any)
    @my_bookings = @user.bookings.upcoming.includes(:space, :listing_to_move).limit(3)
    @show_member_bookings = Flipper.enabled?(:f233_member_bookings, @user)
    @my_bookings = @my_bookings.where.not(status: :cancelled) if @show_member_bookings
    @my_proposals = @user.proposals.includes(:funding_opportunity).order(updated_at: :desc).limit(3)
    @my_draft_events = @user.events.draft.order(updated_at: :desc).limit(3)
    @my_tickets = Ticket.paid.for_email(@user.email_address).eager_load(:event).merge(Event.upcoming)
    @unpaid_bookings = @user.bookings.confirmed.unpaid.includes(:space)

    # Editor items
    if @user.can_edit?
      @pending_bookings = Booking.pending.upcoming.includes(:space, :user).limit(10)
      @unpaid_past_counts = Booking.unpaid_past_counts_for(@pending_bookings.map(&:user_id))
      @date_change_requests = Booking.with_date_change_request.includes(:space, :user, :listing_to_move).limit(10)
      @draft_events = Event.draft.includes(:user).order(updated_at: :desc).limit(10)
    end

    # Owner/admin items
    if @user.can_manage?
      @pending_users = User.where(approved: false).includes(:profile).order(created_at: :desc).limit(10)
      @pending_proposals = Proposal.submitted.includes(:user, :funding_opportunity).order(submitted_at: :desc).limit(10)
    end
  end
end
