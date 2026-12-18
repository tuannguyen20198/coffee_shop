// Lỗi theo khuôn của docs/api.md: { error: { code, message, details? } }.
// `code` tiếng Anh cố định để app rẽ nhánh; `message` tiếng Việt app hiện thẳng cho người dùng.

class AppError extends Error {
  constructor(status, code, message, details) {
    super(message);
    this.status = status;
    this.code = code;
    this.details = details;
  }
}

// Các lỗi việc nào cũng có thể gặp (bảng "Lỗi việc nào cũng có thể gặp").
const validationFailed = (fields) =>
  new AppError(400, 'VALIDATION_FAILED', 'Thông tin gửi lên chưa đúng.', fields ? { fields } : undefined);
const unauthenticated = () => new AppError(401, 'UNAUTHENTICATED', 'Bạn cần đăng nhập lại.');
const notFound = () => new AppError(404, 'NOT_FOUND', 'Không tìm thấy.');
const internalError = () => new AppError(500, 'INTERNAL_ERROR', 'Máy chủ đang gặp sự cố, bạn thử lại sau nhé.');

function toBody(err) {
  const error = { code: err.code, message: err.message };
  if (err.details !== undefined) error.details = err.details;
  return { error };
}

module.exports = { AppError, validationFailed, unauthenticated, notFound, internalError, toBody };
