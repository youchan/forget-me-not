class HomeController < ApplicationController
  def show
    redirect_to sign_in_path unless logged_in?
  end
end
