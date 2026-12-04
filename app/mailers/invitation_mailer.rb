class InvitationMailer < ApplicationMailer
  def invite_email(invitation)
    @invitation = invitation
    @accept_url = invitation_acceptance_url(token: @invitation.token)

    mail(
      to: @invitation.email,
      subject: t(
        ".subject",
        inviter: @invitation.inviter.display_name,
        product_name: product_name
      )
    )
  end
end
