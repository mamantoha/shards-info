class AddSyncDisabledToUsers
  include Lustra::Migration

  def change(dir)
    add_column "users", "sync_disabled", :bool, nullable: false, default: "false"
  end
end
