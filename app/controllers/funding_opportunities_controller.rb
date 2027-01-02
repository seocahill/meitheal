class FundingOpportunitiesController < ApplicationController
  allow_unauthenticated_access only: [ :index, :show ]
  before_action :set_funding_opportunity, only: [ :show, :edit, :update, :destroy ]
  before_action :require_editable, only: [ :edit, :update, :destroy ]

  def index
    @funding_opportunities = FundingOpportunity.all

    if params[:category].present?
      @funding_opportunities = @funding_opportunities.by_category(params[:category])
    end

    # Order by: upcoming first (ordered by deadline), then expired (ordered by deadline desc)
    @funding_opportunities = @funding_opportunities.order(
      Arel.sql("CASE WHEN deadline >= '#{Date.current}' THEN 0 ELSE 1 END,
                CASE WHEN deadline >= '#{Date.current}' THEN deadline ELSE NULL END ASC,
                CASE WHEN deadline < '#{Date.current}' THEN deadline ELSE NULL END DESC")
    )
  end

  def show
    resume_session

    if authenticated?
      @approved_proposals = @funding_opportunity.proposals.approved.includes(:user)
    end
  end

  def new
    @funding_opportunity = FundingOpportunity.new
  end

  def create
    @funding_opportunity = FundingOpportunity.new(funding_opportunity_params)
    @funding_opportunity.created_by = Current.user
    if @funding_opportunity.save
      redirect_to @funding_opportunity, notice: "Funding opportunity created."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @funding_opportunity.update(funding_opportunity_params)
      redirect_to @funding_opportunity, notice: "Funding opportunity updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    # Deleting would cascade to other members' proposals and their documents
    if Flipper.enabled?(:f281_keep_opportunities_with_proposals, Current.user) && @funding_opportunity.proposals.exists?
      redirect_to @funding_opportunity, alert: "This opportunity has proposals, so it can't be deleted."
      return
    end

    @funding_opportunity.destroy
    redirect_to funding_opportunities_path, notice: "Funding opportunity deleted."
  end

  private

  def set_funding_opportunity
    @funding_opportunity = FundingOpportunity.find(params[:id])
  end

  def funding_opportunity_params
    params.require(:funding_opportunity).permit(:title, :organization, :description, :deadline, :amount, :url, :categories)
  end

  def require_editable
    unless @funding_opportunity.editable_by?(Current.user)
      redirect_to funding_opportunities_path, alert: "You don't have permission to do that."
    end
  end
end
