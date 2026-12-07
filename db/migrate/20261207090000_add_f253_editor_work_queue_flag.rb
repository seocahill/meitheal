# Registers the flag so it appears, switched off, in /flipper.
class AddF253EditorWorkQueueFlag < ActiveRecord::Migration[8.1]
  def up
    Flipper.add(:f253_editor_work_queue)
  end

  def down
    Flipper.remove(:f253_editor_work_queue)
  end
end
