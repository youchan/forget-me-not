# タグの管理（追加・名前変更・削除）。カテゴリ編集と同じ、ふつうの
# Rails 画面。タグはカテゴリごとに分かれているので、一覧もカテゴリごとに出す。
# GET /tags.json はタスク画面（Funicular）が絞り込みや付け外しに使う一覧で、
# 全カテゴリ分をカテゴリの並び順で返す。POST /tags.json は同じ画面からの追加。
class TagsController < ApplicationController
  before_action :require_login
  before_action :set_tag, only: %i[ edit update destroy ]

  def index
    @categories = current_user.categories.ordered
    @tags_by_category = current_user.tags.ordered.includes(:category).group_by(&:category_id)
    respond_to do |format|
      format.html
      format.json
    end
  end

  def new
    @tag = current_user.tags.new(category: initial_category)
  end

  def create
    @tag = current_user.tags.new(tag_params)
    saved = @tag.save
    respond_to do |format|
      if saved
        format.html { redirect_to tags_path, notice: "タグを追加したで" }
        format.json { render :show, status: :created }
      else
        format.html { render :new, status: :unprocessable_content }
        format.json { render json: { errors: @tag.errors.map(&:message) }, status: :unprocessable_content }
      end
    end
  end

  def edit
  end

  def update
    if @tag.update(tag_params)
      redirect_to tags_path, notice: "タグを更新したで"
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @tag.destroy!
    redirect_to tags_path, notice: "タグを削除したで", status: :see_other
  end

  private
    def set_tag
      @tag = current_user.tags.find(params.expect(:id))
    end

    # 一覧の「+ 追加」を押したカテゴリ、なければヘッダーで選んでいるカテゴリ
    def initial_category
      current_user.categories.find_by(id: params[:category_id].presence || active_category_id) ||
        current_user.default_category
    end

    def tag_params
      params.expect(tag: [ :name, :category_id ])
    end
end
