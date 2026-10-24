package objectstore

import (
	"context"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"time"

	"github.com/minio/minio-go/v7"
	"github.com/minio/minio-go/v7/pkg/credentials"
)

const MaxObjectBytes = 64 << 20 // 64 MiB
const MaxVoiceBytes = 16 << 20  // 16 MiB
const PresignTTL = 15 * time.Minute

var ErrNotSupported = errors.New("objectstore: operation not supported")

// Store is the object storage surface used by media upload/download.
type Store interface {
	EnsureBucket(ctx context.Context) error
	Put(ctx context.Context, key, contentType string, r io.Reader, size int64) error
	Get(ctx context.Context, key string) (io.ReadCloser, string, int64, error)
	Head(ctx context.Context, key string) (size int64, contentType string, err error)
	Delete(ctx context.Context, key string) error
	PresignPut(ctx context.Context, key, contentType string, ttl time.Duration) (string, error)
	PresignGet(ctx context.Context, key string, ttl time.Duration) (string, error)
}

type MinIO struct {
	client *minio.Client
	bucket string
}

func NewMinIO(endpoint, accessKey, secretKey, bucket string, useSSL bool) (*MinIO, error) {
	client, err := minio.New(endpoint, &minio.Options{
		Creds:  credentials.NewStaticV4(accessKey, secretKey, ""),
		Secure: useSSL,
	})
	if err != nil {
		return nil, fmt.Errorf("minio client: %w", err)
	}
	return &MinIO{client: client, bucket: bucket}, nil
}

func (m *MinIO) EnsureBucket(ctx context.Context) error {
	ok, err := m.client.BucketExists(ctx, m.bucket)
	if err != nil {
		return err
	}
	if ok {
		return nil
	}
	return m.client.MakeBucket(ctx, m.bucket, minio.MakeBucketOptions{})
}

func (m *MinIO) Put(ctx context.Context, key, contentType string, r io.Reader, size int64) error {
	opts := minio.PutObjectOptions{ContentType: contentType}
	_, err := m.client.PutObject(ctx, m.bucket, key, r, size, opts)
	return err
}

func (m *MinIO) Get(ctx context.Context, key string) (io.ReadCloser, string, int64, error) {
	obj, err := m.client.GetObject(ctx, m.bucket, key, minio.GetObjectOptions{})
	if err != nil {
		return nil, "", 0, err
	}
	st, err := obj.Stat()
	if err != nil {
		_ = obj.Close()
		return nil, "", 0, err
	}
	return obj, st.ContentType, st.Size, nil
}

func (m *MinIO) Head(ctx context.Context, key string) (int64, string, error) {
	st, err := m.client.StatObject(ctx, m.bucket, key, minio.StatObjectOptions{})
	if err != nil {
		return 0, "", err
	}
	return st.Size, st.ContentType, nil
}

func (m *MinIO) Delete(ctx context.Context, key string) error {
	return m.client.RemoveObject(ctx, m.bucket, key, minio.RemoveObjectOptions{})
}

func (m *MinIO) PresignPut(ctx context.Context, key, contentType string, ttl time.Duration) (string, error) {
	if ttl <= 0 {
		ttl = PresignTTL
	}
	u, err := m.client.PresignedPutObject(ctx, m.bucket, key, ttl)
	if err != nil {
		return "", err
	}
	return u.String(), nil
}

func (m *MinIO) PresignGet(ctx context.Context, key string, ttl time.Duration) (string, error) {
	if ttl <= 0 {
		ttl = PresignTTL
	}
	u, err := m.client.PresignedGetObject(ctx, m.bucket, key, ttl, url.Values{})
	if err != nil {
		return "", err
	}
	return u.String(), nil
}

// Memory is an in-process Store for unit tests.
type Memory struct {
	objects map[string]memObj
}

type memObj struct {
	contentType string
	data        []byte
}

func NewMemory() *Memory {
	return &Memory{objects: map[string]memObj{}}
}

func (m *Memory) EnsureBucket(context.Context) error { return nil }

func (m *Memory) Put(_ context.Context, key, contentType string, r io.Reader, size int64) error {
	limit := int64(MaxObjectBytes) + 1
	if size >= 0 {
		limit = size + 1
	}
	data, err := io.ReadAll(io.LimitReader(r, limit))
	if err != nil {
		return err
	}
	if size >= 0 && int64(len(data)) != size {
		return fmt.Errorf("size mismatch")
	}
	if int64(len(data)) > int64(MaxObjectBytes) {
		return fmt.Errorf("object too large")
	}
	m.objects[key] = memObj{contentType: contentType, data: data}
	return nil
}

func (m *Memory) Get(_ context.Context, key string) (io.ReadCloser, string, int64, error) {
	o, ok := m.objects[key]
	if !ok {
		return nil, "", 0, minio.ErrorResponse{StatusCode: http.StatusNotFound, Code: "NoSuchKey"}
	}
	return io.NopCloser(newBytesReader(o.data)), o.contentType, int64(len(o.data)), nil
}

func (m *Memory) Head(_ context.Context, key string) (int64, string, error) {
	o, ok := m.objects[key]
	if !ok {
		return 0, "", minio.ErrorResponse{StatusCode: http.StatusNotFound, Code: "NoSuchKey"}
	}
	return int64(len(o.data)), o.contentType, nil
}

func (m *Memory) Delete(_ context.Context, key string) error {
	delete(m.objects, key)
	return nil
}

func (m *Memory) PresignPut(context.Context, string, string, time.Duration) (string, error) {
	return "", ErrNotSupported
}

func (m *Memory) PresignGet(context.Context, string, time.Duration) (string, error) {
	return "", ErrNotSupported
}

type bytesReader struct {
	b []byte
	i int
}

func newBytesReader(b []byte) *bytesReader { return &bytesReader{b: b} }

func (r *bytesReader) Read(p []byte) (int, error) {
	if r.i >= len(r.b) {
		return 0, io.EOF
	}
	n := copy(p, r.b[r.i:])
	r.i += n
	return n, nil
}
