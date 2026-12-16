package tmux

import (
	"bytes"
	"errors"
	"fmt"
	"io"
	"os/exec"
	"slices"
	"strings"

	"github.com/rogemus/tmxu/internal/utils"
)

var (
	ErrCannotCreateSession   = errors.New("cannot create session")
	ErrCannotKillSessions    = errors.New("cannot kill sessions")
	ErrCannotListSessions    = errors.New("cannot list sessions")
	ErrCannotAttachToSession = errors.New("cannot attach to session")
	ErrSessionExists         = errors.New("session already exists")
	ErrNoSession             = errors.New("session not found")
	ErrCannotValidateSession = errors.New("cannot validate session")
	ErrInvalidTemplate       = errors.New("invalid template")
	ErrInvalidSessionName    = errors.New("invalid session name")
)

// sessionPartsCount is the number of fields in one `list-sessions` row. Keep it
// equal to the length of `fields` in buildListSessionsFormat.
const sessionPartsCount = 1

// noServerMarkers are the stderr fragments tmux 3.8 prints when no server is
// reachable: the first when the socket exists but the server is dead, the
// second when the socket or its directory is missing (fresh setup).
var noServerMarkers = [][]byte{
	[]byte("no server running"),
	[]byte("error connecting to"),
}

func hasAnyMarker(stderr []byte, markers [][]byte) bool {
	return slices.ContainsFunc(markers, func(m []byte) bool {
		return bytes.Contains(stderr, m)
	})
}

type SessionData struct {
	Name    string       `json:"session_name"`
	Windows []WindowData `json:"session_windows,omitempty"`
}

// AsTemplate clears the session name and every pane path, so the session can
// be saved as a template and reused under any name.
func (d SessionData) AsTemplate() SessionData {
	d.Name = ""

	for wi := range d.Windows {
		w := &d.Windows[wi]
		for pi := range w.Panes {
			w.Panes[pi].AsTemplate()
		}
	}

	return d
}

func (d SessionData) withPaneDirPath(dirPath string) SessionData {
	windows := slices.Clone(d.Windows)

	for wi := range windows {
		w := &windows[wi]
		panes := slices.Clone(w.Panes)

		for pi := range panes {
			panes[pi].Path = dirPath
		}

		w.Panes = panes
	}

	d.Windows = windows

	return d
}

func NewSession(sessionName, dirPath string) error {
	return createSession(sessionName, dirPath)
}

func createSession(sessionName, dirPath string) error {
	if err := validateSessionName(sessionName); err != nil {
		return err
	}

	out, err := exec.Command("tmux", buildNewSessionCmd(sessionName, dirPath)...).CombinedOutput()
	if err != nil {
		return newSessionError(sessionName, out, err)
	}

	return nil
}

func ListSessions() ([]SessionData, error) {
	o, err := exec.Command("tmux", "list-sessions", "-F", buildListSessionsFormat()).Output()
	if err != nil {
		var ee *exec.ExitError
		if errors.As(err, &ee) && ee.ExitCode() == 1 && hasAnyMarker(ee.Stderr, noServerMarkers) {
			return []SessionData{}, nil
		}

		return nil, fmt.Errorf("%w: %w", ErrCannotListSessions, err)
	}

	sessions, err := parseSessionLines(o)
	if err != nil {
		return nil, fmt.Errorf("%w: %w", ErrCannotListSessions, err)
	}

	return sessions, nil
}

func AttachToSession(name string, in io.Reader, out, errw io.Writer) error {
	cmd := exec.Command("tmux", "attach", "-t", sessionTarget(name))
	cmd.Stdin = in
	cmd.Stdout = out
	cmd.Stderr = errw

	if err := cmd.Run(); err != nil {
		return fmt.Errorf("%w: %s: %w", ErrCannotAttachToSession, name, err)
	}

	return nil
}

func RestoreSession(sessionName, dirPath string, windows []WindowData) error {
	err := createSession(sessionName, dirPath)
	if err != nil {
		return err
	}

	return CreateWindows(sessionName, windows)
}

func KillSessions(sessions []SessionData) error {
	argv := buildKillSessionsCmd(sessions)
	_, err := exec.Command("tmux", argv...).Output()
	if err != nil {
		return fmt.Errorf("%w: %w", ErrCannotKillSessions, err)
	}

	return nil
}

func HasSession(sessionName string) (bool, error) {
	err := exec.Command("tmux", "has-session", "-t", sessionTarget(sessionName)).Run()

	if err != nil {
		var ee *exec.ExitError

		if errors.As(err, &ee) && ee.ExitCode() == 1 {
			return false, nil
		}

		return false, fmt.Errorf("%w %s: %w", ErrCannotValidateSession, sessionName, err)
	}

	return true, nil
}

func parseSessionLines(output []byte) ([]SessionData, error) {
	sessions := make([]SessionData, 0)
	outputLines := strings.SplitSeq(strings.TrimSuffix(string(output), "\n"), "\n")

	for outputLine := range outputLines {
		parts := strings.SplitN(outputLine, lineSafeSeparator, sessionPartsCount)
		if len(parts) != sessionPartsCount {
			return nil, fmt.Errorf("%w: missing parts %d out of %d", ErrCannotParseLine, len(parts), sessionPartsCount)
		}

		session := SessionData{
			Name: parts[0],
		}

		sessions = append(sessions, session)
	}

	return sessions, nil
}

func buildListSessionsFormat() string {
	fields :=
		[]string{
			`#{session_name}`,
		}

	return strings.Join(fields, lineSafeSeparator)
}

func buildKillSessionsCmd(sessions []SessionData) []string {
	argv := make([]string, 0)

	for _, s := range sessions {
		argv = appendCmd(argv, buildKillSessionCmd(s.Name))
	}

	return argv
}

func buildKillSessionCmd(sessionName string) []string {
	return []string{"kill-session", "-t", sessionTarget(sessionName)}
}

func buildNewSessionCmd(sessionName, dirPath string) []string {
	argv := []string{"new-session", "-d", "-s", utils.Escape(sessionName)}

	if dirPath != "" {
		argv = append(argv, "-c", dirPath)
	}

	return argv
}

func newSessionError(sessionName string, out []byte, err error) error {
	msg := strings.TrimSpace(string(out))
	if strings.HasPrefix(msg, "duplicate session:") {
		return fmt.Errorf("%w: %s", ErrSessionExists, sessionName)
	}

	return fmt.Errorf("%w %s: %s: %w", ErrCannotCreateSession, sessionName, msg, err)
}

func sessionTarget(name string) string {
	return "=" + name + ":"
}

func validateSessionName(name string) error {
	if strings.Contains(name, ":") {
		return fmt.Errorf("%w: %q cannot contain ':'", ErrInvalidSessionName, name)
	}

	return nil
}
