FROM golang:1.27-alpine3.24 AS builder
WORKDIR /app
COPY . .
RUN go mod tidy
RUN CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -o main worker/main.go


# 実行用は distroless（シェルもパッケージマネージャもない。CA 証明書とタイムゾーンは入っている）
FROM --platform=linux/arm64 gcr.io/distroless/static-debian13

WORKDIR /app
COPY --from=builder /app/main .

EXPOSE 8080

CMD ["/app/main"]
