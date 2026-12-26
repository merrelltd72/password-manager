# frozen_string_literal: true

Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get 'up' => 'rails/health#show', as: :rails_health_check

  # Defines the root path route ("/")
  # root "posts#index"

  # User routes
  post '/users' => 'users#create'

  # login route
  post '/sessions' => 'sessions#create'
  # check if user is logged in route
  get '/isLoggedIn' => 'sessions#isloggedin'
  # logout route
  delete '/sessions' => 'sessions#destroy'

  # Google login route
  get '/auth/google_oauth2/callback' => 'sessions#oauth_callback'
  get '/auth/failure' => 'sessions#oauth_failure'

  # Account routes
  get '/accounts' => 'accounts#index'
  post '/accounts' => 'accounts#create'
  get '/accounts/:id' => 'accounts#show'
  patch '/accounts/:id' => 'accounts#update'
  delete '/accounts/:id' => 'accounts#destroy'
  post '/account_upload' => 'accounts#upload_accounts'

  # Dashboard route
  get '/dashboard' => 'dashboard#show'

  # Profile routes
  get '/profile' => 'profiles#show'
  patch '/profile' => 'profiles#update'
  patch '/profile/password' => 'profiles#update_password'
  delete '/profile' => 'profiles#destroy'
  post '/profile/sign_out_all' => 'profiles#sign_out_all'

  # Password Reminder route
  post '/reminders' => 'password_reminders#create'

  # Account data import/export routes
  post '/exports/accounts' => 'exports#create'
  get '/exports/:id' => 'exports#show'
  get '/exports/:id/download' => 'exports#download'
  get '/imports' => 'imports#index'

  # Action Cable route for WebSocket connections
  mount ActionCable.server => '/cable'

  # Sidekiq dashboard (HTTP basic auth, configured in config/initializers/sidekiq.rb)
  mount Sidekiq::Web => '/sidekiq'

  resources :reminders, only: %i[index show update destroy], controller: 'password_reminders'

  root to: 'reminders#index'
end
