Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/*
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest

  # Inventory routes
  get "inventory/scan", to: "inventory#scan", as: :inventory_scan
  post "inventory/lookup", to: "inventory#lookup"
  post "inventory/bulk_upload", to: "inventory#bulk_upload"
  resources :inventory, only: [:show] do
    member { post :adjust }
  end

  # Products routes (for JSON API)
  resources :products, only: [:create]

  # Defines the root path route ("/")
  root "inventory#scan"
end
