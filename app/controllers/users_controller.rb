# frozen_string_literal: true

# Controller handling user-related actions such as user creation.
class UsersController < ApplicationController
  throttle 'signup', to: 10, within: 1.hour, only: :create

  # Create new user
  def create
    user = User.new(user_params)
    if user.save
      render json: { message: 'User created successfully' }, status: :created
    else
      render_error(:unprocessable_content, user.errors.full_messages)
    end
  end

  private

  def user_params
    params.permit(:username, :email, :password, :password_confirmation)
  end
end
