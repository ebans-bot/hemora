// Package geo provides the distance and blood compatibility helpers used by
// the growing-radius alert engine.
package geo

import "math"

const earthRadiusKm = 6371.0

// DistanceKm returns the great-circle distance between two points.
func DistanceKm(lat1, lng1, lat2, lng2 float64) float64 {
	dLat := rad(lat2 - lat1)
	dLng := rad(lng2 - lng1)
	a := math.Sin(dLat/2)*math.Sin(dLat/2) +
		math.Cos(rad(lat1))*math.Cos(rad(lat2))*math.Sin(dLng/2)*math.Sin(dLng/2)
	return 2 * earthRadiusKm * math.Atan2(math.Sqrt(a), math.Sqrt(1-a))
}

func rad(deg float64) float64 { return deg * math.Pi / 180 }

// compatibility maps a recipient group to the donor groups that can give to it.
var compatibility = map[string]map[string]bool{
	"O-":  {"O-": true},
	"O+":  {"O-": true, "O+": true},
	"A-":  {"O-": true, "A-": true},
	"A+":  {"O-": true, "O+": true, "A-": true, "A+": true},
	"B-":  {"O-": true, "B-": true},
	"B+":  {"O-": true, "O+": true, "B-": true, "B+": true},
	"AB-": {"O-": true, "A-": true, "B-": true, "AB-": true},
	"AB+": {"O-": true, "O+": true, "A-": true, "A+": true, "B-": true, "B+": true, "AB-": true, "AB+": true},
}

// Group normalises a blood group + rhesus pair, e.g. ("O", "-") -> "O-".
func Group(group, rh string) string {
	if rh != "+" && rh != "-" {
		rh = "+"
	}
	switch group {
	case "O", "A", "B", "AB":
		return group + rh
	}
	return ""
}

// CanDonateTo reports whether a donor can give red cells to a recipient.
func CanDonateTo(donorGroup, donorRh, recipientGroup, recipientRh string) bool {
	donor := Group(donorGroup, donorRh)
	recipient := Group(recipientGroup, recipientRh)
	if donor == "" || recipient == "" {
		return false
	}
	return compatibility[recipient][donor]
}

// CompatibleDonorGroups lists every donor group accepted for a recipient.
func CompatibleDonorGroups(recipientGroup, recipientRh string) []string {
	recipient := Group(recipientGroup, recipientRh)
	out := make([]string, 0, 8)
	for _, g := range []string{"O-", "O+", "A-", "A+", "B-", "B+", "AB-", "AB+"} {
		if compatibility[recipient][g] {
			out = append(out, g)
		}
	}
	return out
}

// SplitGroup turns "O-" into ("O", "-").
func SplitGroup(g string) (string, string) {
	if len(g) < 2 {
		return "", ""
	}
	return g[:len(g)-1], g[len(g)-1:]
}
