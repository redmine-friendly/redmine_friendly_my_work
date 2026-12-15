# frozen_string_literal: true

class MyWorkSearchController < ApplicationController
  include MyWork::ControllerGuard

  def index
    render json: MyWork::Search.new(User.current).call(params[:q])
  end
end
