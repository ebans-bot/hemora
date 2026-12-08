package server

import (
	"regexp"
	"strings"

	"hemora/server/internal/api"
	"hemora/server/internal/auth"
	"hemora/server/internal/geo"
	"hemora/server/internal/model"
	"hemora/server/internal/protocol"
)

var phonePattern = regexp.MustCompile(`^\+?[0-9]{8,15}$`)

func validRole(role string) bool {
	switch role {
	case model.RoleClient, model.RoleHospital:
		return true
	}
	return false
}

func (s *Server) handleRequestCode(c *conn, env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.AuthRequestCode](env)
	if errEnv != nil {
		return errEnv
	}
	phone := auth.NormalisePhone(req.Phone)
	if !phonePattern.MatchString(phone) {
		return c.bad(env.ID, "numéro de téléphone invalide")
	}
	if req.Role != "" && !validRole(req.Role) {
		return c.bad(env.ID, "rôle inconnu")
	}
	existing, found := s.db.UserByPhone(phone)
	role := req.Role
	if found {
		role = existing.Role
	}
	if role == "" {
		role = model.RoleClient
	}
	code, err := s.otp.Issue(phone)
	if err != nil {
		return c.internal(env.ID, err)
	}
	if err := s.channel.SendSMS(phone, "HEMORA: votre code de connexion est "+code+". Il expire dans 5 minutes."); err != nil {
		s.log.Error("envoi du code SMS", "err", err)
	}
	s.log.Info("code de connexion émis", "phone", phone, "role", role, "dev", s.cfg.DevMode)
	res := api.AuthRequestCodeResult{
		Sent: true, ExpiresIn: int(auth.CodeTTL.Seconds()), ExistingUser: found, AccountStatus: role,
	}
	if found {
		res.AccountStatus = existing.Status
	}
	if s.cfg.DevMode {
		res.DevCode = code
	}
	return protocol.NewResponse(env.ID, res)
}

func (s *Server) handleVerifyCode(c *conn, env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.AuthVerifyCode](env)
	if errEnv != nil {
		return errEnv
	}
	phone := auth.NormalisePhone(req.Phone)
	if !phonePattern.MatchString(phone) {
		return c.bad(env.ID, "numéro de téléphone invalide")
	}
	if strings.TrimSpace(req.Code) == "" {
		return c.bad(env.ID, "code manquant")
	}

	user, found := s.db.UserByPhone(phone)
	created := false
	if !found {
		role := req.Role
		if !validRole(role) {
			return c.bad(env.ID, "rôle obligatoire pour créer un compte")
		}
		status := model.StatusActive
		if role == model.RoleHospital {
			status = model.StatusPending
		}
		name := strings.TrimSpace(req.FullName)
		if name == "" {
			name = "Compte " + phone
		}
		u, err := s.db.CreateUser(model.User{
			ID: auth.NewID("usr_"), Phone: phone, Role: role, FullName: name, Status: status,
		})
		if err != nil {
			return c.internal(env.ID, err)
		}
		user = u
		created = true
		// Base réelle : tant qu'aucun personnel n'existe, personne ne peut
		// valider le premier compte hôpital. On l'active et on le rattache au
		// centre de référence ; c'est lui qui validera les comptes suivants.
		if role == model.RoleHospital && s.db.StaffCount() == 0 {
			h, ok := s.db.BootstrapHospital()
			if !ok {
				// Base neuve : aucun centre n'existe encore, on crée celui du
				// compte qui s'inscrit avec les informations saisies.
				h, err = s.db.CreateHospital(model.Hospital{
					ID: auth.NewID("hos_"), Name: name, City: req.City,
					Lat: req.Lat, Lng: req.Lng, Validated: true,
				})
				if err != nil {
					return c.internal(env.ID, err)
				}
				ok = true
			}
			if ok {
				if err := s.db.ActivateStaff(u, h.ID, "Compte de démarrage"); err != nil {
					return c.internal(env.ID, err)
				}
				user.Status = model.StatusActive
				s.log.Info("premier compte hôpital activé automatiquement",
					"phone", phone, "hopital", h.Name)
			}
		}
		if role == model.RoleClient {
			group, rh := req.BloodGroup, req.Rh
			if geo.Group(group, rh) == "" {
				group, rh = "O", "+"
			}
			if _, err := s.db.UpsertDonorProfile(model.DonorProfile{
				UserID: u.ID, BloodGroup: group, Rh: rh, City: req.City,
				Lat: req.Lat, Lng: req.Lng, Available: true,
			}); err != nil {
				return c.internal(env.ID, err)
			}
		}
	}
	if err := s.otp.Verify(phone, req.Code); err != nil {
		return protocol.NewError(env.ID, protocol.CodeUnauthorized, err.Error())
	}
	if user.Status == model.StatusPending {
		return protocol.NewError(env.ID, "pending_validation", "compte en attente de validation par un hôpital")
	}
	if user.Status != model.StatusActive {
		return protocol.NewError(env.ID, protocol.CodeForbidden, "compte suspendu, contactez un administrateur")
	}
	session, err := s.db.CreateSession(user.ID)
	if err != nil {
		return c.internal(env.ID, err)
	}
	c.bind(user, session.Token)
	return protocol.NewResponse(env.ID, s.authResult(user, session.Token, created))
}

func (s *Server) handleTokenAuth(c *conn, env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.AuthToken](env)
	if errEnv != nil {
		return errEnv
	}
	user, ok := s.db.SessionUser(req.Token)
	if !ok {
		return protocol.NewError(env.ID, protocol.CodeUnauthorized, "session expirée, reconnectez-vous")
	}
	if user.Status != model.StatusActive {
		return protocol.NewError(env.ID, protocol.CodeForbidden, "compte inactif")
	}
	c.bind(user, req.Token)
	return protocol.NewResponse(env.ID, s.authResult(user, req.Token, false))
}

func (s *Server) authResult(user model.User, token string, created bool) api.AuthResult {
	res := api.AuthResult{Token: token, User: user}
	if user.Role == model.RoleClient {
		if p, ok := s.db.DonorProfile(user.ID); ok {
			res.Donor = &p
		}
	}
	if h, ok := s.db.HospitalOfStaff(user.ID); ok {
		res.Hospital = &h
	}
	return res
}
