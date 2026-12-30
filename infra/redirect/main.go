// Keeps StockPulse's first URL alive (it is printed on resumes): every request
// is redirected to the current site, same path and query. It stays a container
// image because AWS can't switch a function from image to zip and keep its URL.
package main

import (
	"bytes"
	"encoding/json"
	"log"
	"net/http"
	"os"
	"strings"
)

func location(target, path, query string) string {
	url := strings.TrimRight(target, "/") + "/" + strings.TrimLeft(path, "/")
	if query != "" {
		url += "?" + query
	}
	return url
}

// Lambda's runtime API: fetch the next request, post the response, repeat.
func main() {
	target := os.Getenv("TARGET_URL")
	if target == "" {
		log.Fatal("TARGET_URL is not set")
	}
	api := "http://" + os.Getenv("AWS_LAMBDA_RUNTIME_API") + "/2018-06-01/runtime/invocation/"
	client := &http.Client{} // no timeout: "next" blocks until a request arrives
	for {
		next, err := client.Get(api + "next")
		if err != nil {
			log.Fatal(err)
		}
		var event struct{ RawPath, RawQueryString string }
		err = json.NewDecoder(next.Body).Decode(&event)
		next.Body.Close()
		if err != nil {
			log.Print("unreadable event, redirecting to the home page: ", err)
		}
		body, _ := json.Marshal(map[string]any{
			"statusCode": http.StatusTemporaryRedirect,
			"headers": map[string]string{
				"location":      location(target, event.RawPath, event.RawQueryString),
				"cache-control": "no-store",
			},
		})
		id := next.Header.Get("Lambda-Runtime-Aws-Request-Id")
		done, err := client.Post(api+id+"/response", "application/json", bytes.NewReader(body))
		if err != nil {
			log.Fatal(err)
		}
		done.Body.Close()
	}
}
