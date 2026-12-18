// Đọc ghi bảng devices (máy nhận thông báo).
async function deleteAllForUser(client, userId) {
  await client.query('DELETE FROM devices WHERE user_id = $1', [userId]);
}

module.exports = { deleteAllForUser };
