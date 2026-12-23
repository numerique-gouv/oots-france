module Demonstration
  module Example
    class IdentificationsController < BaseController
      include EndsFranceConnectSession
      include RefusesIdentification

      def create
        instance = Settings.france_connect_instances.find { it.name == params[:france_connect] }
        return redirect_to(demo_path(:root)) if instance.nil?

        result = ::Demo::StartIdentification.call(instance:)
        return refuse_identification(result, version: nil, procedure: nil, entrance: demo_entrance) unless result.success?

        remember_departure(result, instance)
        redirect_to result.authorization_url, allow_other_host: true
      end

      def destroy
        identity = demo_identity(demo_entrance)
        forget_journey

        url = end_of_france_connect_session(identity)
        if url
          session[:france_connect_logout_home] = demo_path(:root)
          return redirect_to(url, allow_other_host: true)
        end

        flash[:alert] = :'controllers.admin.demo.identifications.not_closed' if identity
        redirect_to demo_path(:root)
      end

      private

      def remember_departure(result, instance)
        session[:france_connect] = { state: result.state, nonce: result.nonce, name: instance.name,
                                     procedure:, entrance: demo_entrance.name }
      end

      def forget_journey
        forget_demo_identity(demo_entrance)
        journey = ::Demo::Journey.from_session(session.delete(demo_entrance.journey_key))
        ::Demo::Card.forget(journey.id) if journey
      end
    end
  end
end
