class User
  include Lustra::Model
  include HasProvider

  primary_key

  column provider : String
  column provider_id : Int32
  column login : String
  column path : String?
  column name : String?
  column synced_at : Time
  column created_at : Time?
  column kind : String
  column avatar_url : String?
  column bio : String?
  column location : String?
  column company : String?
  column email : String?
  column website : String?
  column ignore : Bool = false
  column sync_disabled : Bool, presence: false

  has_many repositories : Repository

  scope(:published) { where({ignore: false}) }

  def decorate
    @delegator ||= UserDelegator.delegate(self)
  end

  scope(:sync_enabled) { where(sync_disabled: false) }

  def delete_if_sync_enabled
    Lustra::SQL.transaction do
      user = User.query.with_lock.find(id)
      next if user.nil? || user.sync_disabled?

      user.delete
    end
  end

  def resync!
    return if sync_disabled?

    case provider
    when "github"
      GithubHelpers.resync_user(self)
    when "gitlab"
      GitlabHelpers.resync_user(self)
    when "codeberg"
      CodebergHelpers.resync_user(self)
    end
  end
end
