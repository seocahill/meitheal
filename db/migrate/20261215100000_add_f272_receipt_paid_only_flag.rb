# Registers the flag so it appears, switched off, in /flipper.
class AddF272ReceiptPaidOnlyFlag < ActiveRecord::Migration[8.1]
  def up
    Flipper.add(:f272_receipt_paid_only)
  end

  def down
    Flipper.remove(:f272_receipt_paid_only)
  end
end
