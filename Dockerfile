FROM --platform=$BUILDPLATFORM golang:1.27 AS builder

WORKDIR /workspace

ADD go.mod .
ADD go.sum .
RUN go mod download

ADD . .
ARG TARGETARCH
RUN CGO_ENABLED=0 GOOS=linux GOARCH=$TARGETARCH go build -ldflags="-w -s" -o config-reloader-sidecar .

RUN apt update \
 && apt install upx \
 && upx --best --lzma config-reloader-sidecar

FROM scratch

COPY --from=builder /workspace/config-reloader-sidecar .

CMD ["/config-reloader-sidecar"]
