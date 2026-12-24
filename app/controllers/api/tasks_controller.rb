class Api::TasksController < Api::BaseController
  # GET /api/tasks
  #   tag:  タグ名。付けると、そのタグが付いたタスクだけを返す
  #   done: false なら未完了、true なら完了だけを返す。なければ両方
  def index
    unless [ nil, "true", "false" ].include?(params[:done])
      return render json: { error: "done は true か false にしてや" }, status: :bad_request
    end

    @tasks = current_user.tasks.ordered.includes(:category, :tags, :parent)
    @tasks = @tasks.where(id: tagged_task_ids(params[:tag].to_s)) if params[:tag].present?
    @tasks = @tasks.where(completed_at: nil) if params[:done] == "false"
    @tasks = @tasks.where.not(completed_at: nil) if params[:done] == "true"
  end

  private

  # タグで直接 join すると、返すタスクの tags までそのタグだけに絞られてしまうので、id で絞る
  def tagged_task_ids(name)
    Tagging.joins(:tag).where(tags: { user_id: current_user.id, name: name }).select(:task_id)
  end
end
