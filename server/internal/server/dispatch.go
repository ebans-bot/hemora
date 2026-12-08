package server

import "hemora/server/internal/protocol"

// dispatch routes an authenticated request to its handler. The list is the
// reference contract; docs/protocole.md keeps the same table in prose.
func (s *Server) dispatch(c *conn, env *protocol.Envelope) *protocol.Envelope {
	switch env.Type {
	// profile & account
	case "profile_get":
		return c.profileGet(env)
	case "profile_update":
		return c.profileUpdate(env)
	case "auth_logout":
		return c.logout(env)
	// hospitals & stock
	case "hospital_list":
		return c.hospitalList(env)
	case "hospital_get":
		return c.hospitalGet(env)
	case "hospital_update":
		return c.hospitalUpdate(env)
	case "stock_list":
		return c.stockList(env)
	case "stock_update":
		return c.stockUpdate(env)
	// blood requests & alerts
	case "request_create":
		return c.requestCreate(env)
	case "request_list":
		return c.requestList(env)
	case "request_get":
		return c.requestGet(env)
	case "request_close":
		return c.requestClose(env)
	case "alert_list":
		return c.alertList(env)
	case "alert_response":
		return c.alertResponse(env)
	// appointments, donations & results
	case "appointment_create":
		return c.appointmentCreate(env)
	case "appointment_list":
		return c.appointmentList(env)
	case "appointment_status":
		return c.appointmentStatus(env)
	case "donation_record":
		return c.donationRecord(env)
	case "result_submit":
		return c.resultSubmit(env)
	case "results_get":
		return c.resultsGet(env)
	case "analyses_lock":
		return c.analysesLock(env)
	case "analyses_unlock":
		return c.analysesUnlock(env)
	// subscriptions & QR
	case "subscription_qr":
		return c.subscriptionQR(env)
	case "subscription_list":
		return c.subscriptionList(env)
	case "subscription_remove":
		return c.subscriptionRemove(env)
	case "staff_subscribers":
		return c.staffSubscribers(env)
	case "staff_qr_get":
		return c.staffQRGet(env)
	case "staff_qr_rotate":
		return c.staffQRRotate(env)
	// content
	case "campaign_list":
		return c.campaignList(env)
	case "campaign_create":
		return c.campaignCreate(env)
	case "quiz_theme_list":
		return c.quizThemes(env)
	case "quiz_get":
		return c.quizGet(env)
	case "quiz_submit":
		return c.quizSubmit(env)
	case "quiz_attempts":
		return c.quizAttempts(env)
	case "quiz_theme_create":
		return c.quizThemeCreate(env)
	case "training_list":
		return c.trainingList(env)
	case "training_get":
		return c.trainingGet(env)
	case "training_complete":
		return c.trainingComplete(env)
	case "training_create":
		return c.trainingCreate(env)
	case "attestation_list":
		return c.attestationList(env)
	case "epidemic_list":
		return c.epidemicList(env)
	case "epidemic_validate":
		return c.epidemicValidate(env)
	// proposals (client initiative, hospital decision)
	case "proposal_create":
		return c.proposalCreate(env)
	case "proposal_list":
		return c.proposalList(env)
	case "proposal_decide":
		return c.proposalDecide(env)
	case "proposal_cancel":
		return c.proposalCancel(env)
	// notifications
	case "notification_list":
		return c.notificationList(env)
	case "notification_read":
		return c.notificationRead(env)
	// mother & child
	case "child_create":
		return c.childCreate(env)
	case "child_list":
		return c.childList(env)
	case "vaccination_add":
		return c.vaccinationAdd(env)
	case "vaccination_list":
		return c.vaccinationList(env)
	case "reminder_list":
		return c.reminderList(env)
	case "reminder_done":
		return c.reminderDone(env)
	// donor settings
	case "donor_set_availability":
		return c.donorAvailability(env)
	case "donor_set_location":
		return c.donorLocation(env)
	// staff tools
	case "account_validate":
		return c.accountValidate(env)
	// development helpers
	case "dev_outbox":
		return c.devOutbox(env)
	default:
		return protocol.NewError(env.ID, protocol.CodeUnsupported, "type de message inconnu: "+env.Type)
	}
}
