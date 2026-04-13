FROM ruby:3.2.6

RUN apt-get update -y && apt-get install -y nodejs postgresql-client && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY Gemfile Gemfile.lock ./
RUN bundle install

COPY . .
EXPOSE 3000
