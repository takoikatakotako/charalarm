FROM golang:1.27-alpine3.24 AS builder
WORKDIR /app
COPY . .
RUN go mod tidy
RUN CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -o main admin_api/main.go


# 実行用は distroless（シェルもパッケージマネージャもない。CA 証明書とタイムゾーンは入っている）
FROM gcr.io/distroless/static-debian13

WORKDIR /app
COPY --from=builder /app/main .

COPY --from=public.ecr.aws/awsguru/aws-lambda-adapter:1.1.0 /lambda-adapter /opt/extensions/lambda-adapter

EXPOSE 8080

CMD ["/app/main"]
