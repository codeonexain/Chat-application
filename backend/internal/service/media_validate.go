package service

import (
	"bytes"
	"strings"

	"github.com/relay/chat/internal/platform/objectstore"
)

const MaxUserMediaBytes = 5 << 30 // 5 GiB

func allowedMediaContentType(ct string) bool {
	ct = strings.ToLower(strings.TrimSpace(strings.Split(ct, ";")[0]))
	switch ct {
	case "image/jpeg", "image/png", "image/webp", "image/gif",
		"application/octet-stream", "application/pdf",
		"video/mp4", "audio/mpeg", "audio/mp4", "audio/ogg",
		"audio/webm", "audio/wav", "audio/x-wav", "audio/aac":
		return true
	default:
		return strings.HasPrefix(ct, "audio/")
	}
}

func isAudioContentType(ct string) bool {
	ct = strings.ToLower(strings.TrimSpace(strings.Split(ct, ";")[0]))
	return strings.HasPrefix(ct, "audio/")
}

func maxBytesForContentType(ct string) int64 {
	if isAudioContentType(ct) {
		return objectstore.MaxVoiceBytes
	}
	return objectstore.MaxObjectBytes
}

// sniffContentType returns a guessed MIME from magic bytes, or empty if unknown.
func sniffContentType(head []byte) string {
	if len(head) >= 3 && head[0] == 0xff && head[1] == 0xd8 && head[2] == 0xff {
		return "image/jpeg"
	}
	if len(head) >= 8 && bytes.Equal(head[:8], []byte{0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n'}) {
		return "image/png"
	}
	if len(head) >= 6 && (bytes.Equal(head[:6], []byte("GIF87a")) || bytes.Equal(head[:6], []byte("GIF89a"))) {
		return "image/gif"
	}
	if len(head) >= 12 && bytes.Equal(head[:4], []byte("RIFF")) && bytes.Equal(head[8:12], []byte("WEBP")) {
		return "image/webp"
	}
	if len(head) >= 4 && bytes.Equal(head[:4], []byte("%PDF")) {
		return "application/pdf"
	}
	if len(head) >= 4 && bytes.Equal(head[:4], []byte{0x00, 0x00, 0x00, 0x18}) ||
		(len(head) >= 8 && bytes.Equal(head[4:8], []byte("ftyp"))) {
		return "video/mp4"
	}
	if len(head) >= 3 && bytes.Equal(head[:3], []byte("ID3")) {
		return "audio/mpeg"
	}
	if len(head) >= 2 && head[0] == 0xff && (head[1]&0xe0) == 0xe0 {
		return "audio/mpeg"
	}
	if len(head) >= 4 && bytes.Equal(head[:4], []byte("OggS")) {
		return "audio/ogg"
	}
	if len(head) >= 12 && bytes.Equal(head[:4], []byte("RIFF")) && bytes.Equal(head[8:12], []byte("WAVE")) {
		return "audio/wav"
	}
	return ""
}

func contentTypeCompatible(declared, sniffed string) bool {
	declared = strings.ToLower(strings.TrimSpace(strings.Split(declared, ";")[0]))
	if declared == "application/octet-stream" {
		return true // E2EE ciphertext
	}
	if sniffed == "" {
		return true // unknown magic — rely on allowlist of declared
	}
	if declared == sniffed {
		return true
	}
	// allow audio/* family mismatches within audio
	if strings.HasPrefix(declared, "audio/") && strings.HasPrefix(sniffed, "audio/") {
		return true
	}
	return false
}
