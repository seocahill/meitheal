# Registers the flag so it appears, switched off, in /flipper.
class AddF291LightHomeBackgroundFlag < ActiveRecord::Migration[8.1]
  def up
    Flipper.add(:f291_light_home_background)
  end

  def down
    Flipper.remove(:f291_light_home_background)
  end
end
