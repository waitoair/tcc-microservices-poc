Rails.application.routes.draw do
  resources :expenses, only: [ :create ]
end
