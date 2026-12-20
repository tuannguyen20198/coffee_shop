// Dừng server gọn khi nhận SIGTERM (docker stop, máy chủ triển khai) hoặc SIGINT (Ctrl+C):
// 1) thôi nhận kết nối mới; 2) báo các kênh WebSocket đóng với mã 1001 (app tự nối lại khi server lên lại);
// 3) chờ các lần gọi đang dở trả lời xong; 4) đóng kết nối database; 5) thoát với mã 0.
// Quá `timeoutMs` mà chưa xong (kết nối treo) thì thoát luôn với mã 1, để không bị giết giữa chừng mà không biết lý do.

const CLOSE_GOING_AWAY = 1001;

function createShutdown({ server, wss, closeDb, timeoutMs = 8000, log = console.log, exit = process.exit }) {
  let stopping = false;

  return function shutdown(signal) {
    if (stopping) return; // nhận tín hiệu lần hai trong lúc đang dừng: bỏ qua
    stopping = true;
    log(`Nhận ${signal}, đang dừng server…`);

    const force = setTimeout(() => {
      log(`Dừng quá ${timeoutMs / 1000} giây, thoát luôn.`);
      exit(1);
    }, timeoutMs);
    force.unref();

    // Kênh WebSocket giữ kết nối mãi, phải đóng chủ động thì server.close mới xong được.
    for (const ws of wss?.clients ?? []) ws.close(CLOSE_GOING_AWAY, 'Server dang dung');

    server.close(async (err) => {
      try {
        await closeDb();
      } catch (dbErr) {
        log(`Đóng database lỗi: ${dbErr.message}`);
      }
      clearTimeout(force);
      log('Đã dừng server.');
      exit(err ? 1 : 0);
    });
    // Kết nối HTTP đang rảnh (keep-alive) thì đóng ngay; kết nối đang trả lời dở thì chờ trả xong.
    server.closeIdleConnections();
  };
}

module.exports = { createShutdown, CLOSE_GOING_AWAY };
