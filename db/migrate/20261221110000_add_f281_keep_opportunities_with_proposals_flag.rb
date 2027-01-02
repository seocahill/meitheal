# Registers the flag so it appears, switched off, in /flipper.
class AddF281KeepOpportunitiesWithProposalsFlag < ActiveRecord::Migration[8.1]
  def up
    Flipper.add(:f281_keep_opportunities_with_proposals)
  end

  def down
    Flipper.remove(:f281_keep_opportunities_with_proposals)
  end
end
