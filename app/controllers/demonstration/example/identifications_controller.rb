module Demonstration
  module Example
    # The sign-in and the sign-out of the example procedure, as those of the
    # demonstration procedure, under its own entrance: identifying here leaves
    # the walk of `/demonstration` as it was, and the other way round
    # (OOTS-408 RG11).
    #
    # The departure names the procedure and no line: the return opens the
    # journey under the one France prefers, which a card naming none is
    # played in when the correspondent speaks it.
    class IdentificationsController < BaseController
      include EndsFranceConnectSession
      include RefusesIdentification

      def create
        instance = Settings.france_connect_instances.find { it.name == params[:france_connect] }
        return redirect_to(demonstration_example_root_path) if instance.nil?

        result = ::Demo::StartIdentification.call(instance:)
        return refuse_identification(result, version: nil, procedure: nil, entrance: demo_entrance) unless result.success?

        remember_departure(result, instance)
        redirect_to result.authorization_url, allow_other_host: true
      end

      # The identity, the journey and its cards are forgotten before the end of
      # the FranceConnect+ session is prepared, as on the demonstration
      # procedure; the return from it lands on the home of this procedure.
      def destroy
        identity = demo_identity(demo_entrance)
        forget_journey

        url = end_of_france_connect_session(identity)
        if url
          session[:france_connect_logout_home] = demonstration_example_root_path
          return redirect_to(url, allow_other_host: true)
        end

        flash[:alert] = :'controllers.admin.demo.identifications.not_closed' if identity
        redirect_to demonstration_example_root_path
      end

      private

      def remember_departure(result, instance)
        session[:france_connect] = { state: result.state, nonce: result.nonce, name: instance.name,
                                     procedure: PROCEDURE, entrance: demo_entrance.name }
      end

      def forget_journey
        forget_demo_identity(demo_entrance)
        journey = ::Demo::Journey.from_session(session.delete(demo_entrance.journey_key))
        ::Demo::Card.forget(journey.id) if journey
      end
    end
  end
end
