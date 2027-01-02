# Registers the flag so it appears, switched off, in /flipper.
class AddF289PublicPhoneMenuFlag < ActiveRecord::Migration[8.1]
  def up
    Flipper.add(:f289_public_phone_menu)
  end

  def down
    Flipper.remove(:f289_public_phone_menu)
  end
end
