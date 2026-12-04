# Be sure to restart your server when you modify this file.

# Version of your assets, change this if you want to expire all your assets.
Rails.application.config.assets.version = "1.0"

# Add additional assets to the asset load path.
# Rails.application.config.assets.paths << Emoji.images_path

# Swagger UI, which `/api/docs` serves from the application: swagger-ui-dist
# 5.35.1, its bundle and stylesheet as published, licensed under Apache 2.0.
Rails.application.config.assets.paths << Rails.root.join('vendor/swagger-ui')
