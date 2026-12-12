// Commande hemora-client : client Go d'Hémora.
//
// Le programme tient la connexion TCP/TLS et le protocole. L'interface
// graphique lui parle par deux tubes, une ligne JSON par message :
//
//	stdin   {"op":"configure","host":"127.0.0.1","port":8000,"tls":true,"allow_bad_cert":true}
//	        {"op":"connect","rid":"c1"}
//	        {"op":"request","rid":"d1","type":"auth_verify_code","data":{...}}
//	        {"op":"disconnect","rid":"s1"}
//	        {"op":"quit"}
//
//	stdout  {"kind":"ready"}
//	        {"kind":"state","state":"connected","reconnected":false}
//	        {"kind":"response","rid":"d1","ok":true,"data":{...}}
//	        {"kind":"response","rid":"d1","ok":false,"error":{"code":"...","message":"..."}}
//	        {"kind":"event","event":"notification","data":{...}}
//
// Seul stdout porte du JSON de protocole ; les journaux vont sur stderr.
package main

import (
	"bufio"
	"context"
	"encoding/json"
	"fmt"
	"os"
	"sync"
	"time"

	"hemora/goclient"
)

type command struct {
	Op           string          `json:"op"`
	RID          string          `json:"rid"`
	Host         string          `json:"host"`
	Port         int             `json:"port"`
	TLS          *bool           `json:"tls"`
	AllowBadCert *bool           `json:"allow_bad_cert"`
	Type         string          `json:"type"`
	Data         json.RawMessage `json:"data"`
}

type outbound struct {
	Kind        string          `json:"kind"`
	State       string          `json:"state,omitempty"`
	Reconnected bool            `json:"reconnected,omitempty"`
	RID         string          `json:"rid,omitempty"`
	OK          *bool           `json:"ok,omitempty"`
	Event       string          `json:"event,omitempty"`
	Data        json.RawMessage `json:"data,omitempty"`
	Error       *outError       `json:"error,omitempty"`
}

type outError struct {
	Code    string `json:"code"`
	Message string `json:"message"`
}

// writer sérialise les écritures sur stdout.
type writer struct {
	mu sync.Mutex
	w  *bufio.Writer
}

func (o *writer) send(v outbound) {
	o.mu.Lock()
	defer o.mu.Unlock()
	line, err := json.Marshal(v)
	if err != nil {
		fmt.Fprintf(os.Stderr, "json: %v\n", err)
		return
	}
	if _, err := o.w.Write(append(line, '\n')); err != nil {
		fmt.Fprintf(os.Stderr, "stdout: %v\n", err)
		return
	}
	if err := o.w.Flush(); err != nil {
		fmt.Fprintf(os.Stderr, "flush: %v\n", err)
	}
}

func ok(v bool) *bool { return &v }

func main() {
	out := &writer{w: bufio.NewWriter(os.Stdout)}
	cli := client.New(client.Options{Host: "127.0.0.1", Port: 8000, TLS: true, AllowBadCertificate: true})

	// Les flux sont relayés jusqu'à la fin du processus.
	go func() {
		for change := range cli.States() {
			out.send(outbound{Kind: "state", State: string(change.State), Reconnected: change.Reconnected})
		}
	}()
	go func() {
		for ev := range cli.Events() {
			out.send(outbound{Kind: "event", Event: ev.Name, Data: ev.Data})
		}
	}()

	out.send(outbound{Kind: "ready"})

	scanner := bufio.NewScanner(os.Stdin)
	scanner.Buffer(make([]byte, 0, 64*1024), 2*1024*1024)

	for scanner.Scan() {
		line := scanner.Bytes()
		if len(line) == 0 {
			continue
		}
		var cmd command
		if err := json.Unmarshal(line, &cmd); err != nil {
			fmt.Fprintf(os.Stderr, "commande illisible: %v\n", err)
			continue
		}

		switch cmd.Op {
		case "configure":
			opt := cli.Options()
			if cmd.Host != "" {
				opt.Host = cmd.Host
			}
			if cmd.Port > 0 {
				opt.Port = cmd.Port
			}
			if cmd.TLS != nil {
				opt.TLS = *cmd.TLS
			}
			if cmd.AllowBadCert != nil {
				opt.AllowBadCertificate = *cmd.AllowBadCert
			}
			cli.Configure(opt)
			out.send(outbound{Kind: "response", RID: cmd.RID, OK: ok(true)})

		case "connect":
			ctx, cancel := context.WithTimeout(context.Background(), client.DialTimeout+2*time.Second)
			err := cli.Connect(ctx)
			cancel()
			if err != nil {
				out.send(outbound{Kind: "response", RID: cmd.RID, OK: ok(false), Error: toOutError(err)})
				continue
			}
			out.send(outbound{Kind: "response", RID: cmd.RID, OK: ok(true)})

		case "request":
			go func(cmd command) {
				data, err := cli.Request(context.Background(), cmd.Type, cmd.Data)
				if err != nil {
					out.send(outbound{Kind: "response", RID: cmd.RID, OK: ok(false), Error: toOutError(err)})
					return
				}
				out.send(outbound{Kind: "response", RID: cmd.RID, OK: ok(true), Data: data})
			}(cmd)

		case "disconnect":
			cli.Disconnect()
			out.send(outbound{Kind: "response", RID: cmd.RID, OK: ok(true)})

		case "quit":
			cli.Close()
			return

		default:
			out.send(outbound{Kind: "response", RID: cmd.RID, OK: ok(false),
				Error: &outError{"bad_request", "Commande inconnue : " + cmd.Op}})
		}
	}

	cli.Close()
}

func toOutError(err error) *outError {
	if ce, found := err.(*client.CallError); found {
		return &outError{Code: ce.Code, Message: ce.Message}
	}
	return &outError{Code: "internal", Message: err.Error()}
}
