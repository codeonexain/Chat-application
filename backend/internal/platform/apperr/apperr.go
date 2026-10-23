package apperr

import (
	"errors"
	"fmt"
	"net/http"
)

// Code is a stable machine-readable error code for clients.
type Code string

const (
	CodeBadRequest   Code = "BAD_REQUEST"
	CodeUnauthorized Code = "UNAUTHORIZED"
	CodeForbidden    Code = "FORBIDDEN"
	CodeNotFound     Code = "NOT_FOUND"
	CodeConflict     Code = "CONFLICT"
	CodeRateLimited  Code = "RATE_LIMITED"
	CodeValidation   Code = "VALIDATION_ERROR"
	CodeInternal     Code = "INTERNAL"
	CodeUnavailable  Code = "SERVICE_UNAVAILABLE"
)

// Error is a typed API error. Stack traces never go to clients.
type Error struct {
	Code       Code
	Message    string
	HTTPStatus int
	Details    map[string]any
	Err        error
}

func (e *Error) Error() string {
	if e.Err != nil {
		return fmt.Sprintf("%s: %v", e.Message, e.Err)
	}
	return e.Message
}

func (e *Error) Unwrap() error { return e.Err }

func New(code Code, status int, message string) *Error {
	return &Error{Code: code, HTTPStatus: status, Message: message}
}

func Wrap(code Code, status int, message string, err error) *Error {
	return &Error{Code: code, HTTPStatus: status, Message: message, Err: err}
}

func WithDetails(err *Error, details map[string]any) *Error {
	clone := *err
	clone.Details = details
	return &clone
}

func BadRequest(msg string) *Error {
	return New(CodeBadRequest, http.StatusBadRequest, msg)
}

func Unauthorized(msg string) *Error {
	return New(CodeUnauthorized, http.StatusUnauthorized, msg)
}

func NotFound(msg string) *Error {
	return New(CodeNotFound, http.StatusNotFound, msg)
}

func Conflict(msg string) *Error {
	return New(CodeConflict, http.StatusConflict, msg)
}

func RateLimited(msg string) *Error {
	return New(CodeRateLimited, http.StatusTooManyRequests, msg)
}

func Internal(err error) *Error {
	return Wrap(CodeInternal, http.StatusInternalServerError, "internal error", err)
}

func Unavailable(msg string) *Error {
	return New(CodeUnavailable, http.StatusServiceUnavailable, msg)
}

func As(err error) (*Error, bool) {
	var ae *Error
	if errors.As(err, &ae) {
		return ae, true
	}
	return nil, false
}
