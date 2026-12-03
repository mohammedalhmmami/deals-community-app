/** Unified error taxonomy — every API error returns { error: { code, message, details? } }. */
export type ErrorCode =
  | 'VALIDATION_ERROR'
  | 'UNAUTHORIZED'
  | 'FORBIDDEN'
  | 'NOT_FOUND'
  | 'CONFLICT'
  | 'RATE_LIMITED'
  | 'OTP_INVALID'
  | 'OTP_EXPIRED'
  | 'OTP_TOO_MANY_ATTEMPTS'
  | 'ALREADY_VOTED'
  | 'ALREADY_EXISTS'
  | 'INVALID_STATE'
  | 'INTERNAL_ERROR';

export const ERROR_STATUS: Record<ErrorCode, number> = {
  VALIDATION_ERROR: 400,
  UNAUTHORIZED: 401,
  FORBIDDEN: 403,
  NOT_FOUND: 404,
  CONFLICT: 409,
  RATE_LIMITED: 429,
  OTP_INVALID: 400,
  OTP_EXPIRED: 400,
  OTP_TOO_MANY_ATTEMPTS: 429,
  ALREADY_VOTED: 409,
  ALREADY_EXISTS: 409,
  INVALID_STATE: 422,
  INTERNAL_ERROR: 500,
};

export class ApiError extends Error {
  readonly code: ErrorCode;
  readonly status: number;
  readonly details?: unknown;
  constructor(code: ErrorCode, message: string, details?: unknown) {
    super(message);
    this.code = code;
    this.status = ERROR_STATUS[code];
    this.details = details;
  }
}

export const notFound = (what = 'المورد'): ApiError => new ApiError('NOT_FOUND', `${what} غير موجود`);
export const forbidden = (msg = 'ليس لديك صلاحية لهذا الإجراء'): ApiError => new ApiError('FORBIDDEN', msg);
export const unauthorized = (msg = 'يلزم تسجيل الدخول'): ApiError => new ApiError('UNAUTHORIZED', msg);
export const conflict = (msg: string, code: ErrorCode = 'CONFLICT'): ApiError => new ApiError(code, msg);
