package utils

import "strings"

func Escape(s string) string {
	s = strings.ReplaceAll(s, "#", "##")
	if before, ok := strings.CutSuffix(s, ";"); ok {
		s = before + `\;`
	}

	return s
}
