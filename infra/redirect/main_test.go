package main

import "testing"

func TestLocation(t *testing.T) {
	for _, c := range [][4]string{
		{"https://new.example/", "/", "", "https://new.example/"},
		{"https://new.example/", "/api/search", "q=a%20b", "https://new.example/api/search?q=a%20b"},
		{"https://new.example", "//evil.example", "", "https://new.example/evil.example"},
		{"https://new.example/", "", "", "https://new.example/"},
	} {
		if got := location(c[0], c[1], c[2]); got != c[3] {
			t.Errorf("location(%q, %q, %q) = %q, want %q", c[0], c[1], c[2], got, c[3])
		}
	}
}
