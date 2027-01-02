# Registers the flag so it appears, switched off, in /flipper.
class AddF280ProposalOutcomeFlag < ActiveRecord::Migration[8.1]
  def up
    Flipper.add(:f280_proposal_outcome)
  end

  def down
    Flipper.remove(:f280_proposal_outcome)
  end
end
