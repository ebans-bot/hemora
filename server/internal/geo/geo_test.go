package geo

import "testing"

func TestCompatibility(t *testing.T) {
	cases := []struct {
		donorGroup, donorRh, recGroup, recRh string
		want                                 bool
	}{
		{"O", "-", "A", "+", true},
		{"O", "+", "O", "-", false},
		{"A", "+", "B", "+", false},
		{"B", "-", "AB", "+", true},
		{"AB", "+", "O", "-", false},
		{"A", "-", "A", "+", true},
		{"A", "+", "A", "-", false},
	}
	for _, c := range cases {
		if got := CanDonateTo(c.donorGroup, c.donorRh, c.recGroup, c.recRh); got != c.want {
			t.Errorf("%s%s -> %s%s = %v, want %v", c.donorGroup, c.donorRh, c.recGroup, c.recRh, got, c.want)
		}
	}
}

func TestDistance(t *testing.T) {
	// Yaoundé -> Bafoussam is roughly 250 km.
	d := DistanceKm(3.8667, 11.5167, 5.4781, 10.4176)
	if d < 200 || d > 230 {
		t.Fatalf("distance = %.1f km, want ~217 km", d)
	}
}
