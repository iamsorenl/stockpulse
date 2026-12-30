FROM golang:1.25-alpine AS build
WORKDIR /src
COPY go.mod main.go ./
RUN CGO_ENABLED=0 go build -ldflags="-s -w" -o /redirect .

FROM scratch
COPY --from=build /redirect /redirect
ENTRYPOINT ["/redirect"]
