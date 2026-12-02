#include "server/core/asio_server.h"
#include "common/utils/logger.h"
#include "common/constants.h"
#include "server/db/database.h"
#include "server/handlers/user_handler.h"
#include <iostream>
#include <algorithm>
#include <cctype>
#include <chrono>
#include <deque>
#include <unordered_map>
#include <unordered_set>
#include <nlohmann/json.hpp>

namespace asio = boost::asio;
namespace chatties {
namespace server {

// ─── Connection: đại diện 1 client đang kết nối ───────────────────────────
class Connection : public std::enable_shared_from_this<Connection> {
public:
    enum class State { Unauthenticated, Authenticated };

    Connection(asio::ip::tcp::socket socket,
               std::vector<std::shared_ptr<Connection>>& connections,
               db::Database& db,
               UserHandler& user_handler)
        : socket_(std::move(socket))
        , buffer_(chatties::MAX_MESSAGE_SIZE)
        , connections_(connections)
        , db_(db)
        , user_handler_(user_handler)
    {}

    void start() {
        utils::Logger::instance().info("[Connection] Client mới kết nối.");
        do_read();
    }

    void deliver(const std::string& data) {
        bool write_in_progress = !write_queue_.empty();
        write_queue_.push_back(data);
        if (!write_in_progress) {
            do_write();
        }
    }

    bool is_authenticated() const { return state_ == State::Authenticated; }
    uint32_t user_id() const { return user_id_; }   // [Presence] cho danh sách online
    const std::string& status() const { return status_; }
    bool is_viewing(uint32_t channel_id) const {
        return state_ == State::Authenticated && current_channel_id_ == channel_id;
    }

    // Gửi lại danh sách server/channel nếu user_id_ nằm trong tập pre-fetched.
    void refresh_ready_if_user_in(const std::unordered_set<uint32_t>& members) {
        if (state_ == State::Authenticated && members.count(user_id_))
            send_ready();
    }

    // [M6] Gửi mention.ping nếu user này bị nhắc và KHÔNG đang xem channel đó.
    void notify_mention_if(const std::unordered_set<uint32_t>& mentioned,
                           uint32_t channel_id, const nlohmann::json& ping) {
        if (state_ == State::Authenticated
            && mentioned.count(user_id_)
            && current_channel_id_ != channel_id) {
            send_op("mention.ping", ping);
        }
    }

    // [M6] Báo có tin mới ở channel cho thành viên KHÔNG đang xem (để tăng unread).
    void notify_activity_if(const std::unordered_set<uint32_t>& members,
                            uint32_t channel_id, const nlohmann::json& activity) {
        if (state_ == State::Authenticated
            && members.count(user_id_)
            && current_channel_id_ != channel_id) {
            send_op("channel.activity", activity);
        }
    }

    // [M6-6B] Đẩy lại danh sách bạn bè / DM cho đúng user (nếu đang online).
    void send_friend_list_if(uint32_t uid) {
        if (state_ == State::Authenticated && user_id_ == uid) send_friend_list();
    }
    void send_dm_list_if(uint32_t uid) {
        if (state_ == State::Authenticated && user_id_ == uid) send_dm_list();
    }

private:
    void send_op(const std::string& op, const nlohmann::json& data) {
        nlohmann::json env;
        env["op"]   = op;
        env["data"] = data;
        // error_handler::replace: tránh ném lỗi nếu có UTF-8 không hợp lệ.
        deliver(env.dump(-1, ' ', false,
                         nlohmann::json::error_handler_t::replace) + "\n");
    }

    void send_error(const std::string& reason) {
        send_op("error", { {"reason", reason} });
    }

    void do_read() {
        auto self = shared_from_this();
        asio::async_read_until(socket_, buffer_, '\n',
            [this, self](std::error_code ec, std::size_t length) {
                if (!ec) {
                    std::string line(
                        asio::buffers_begin(buffer_.data()),
                        asio::buffers_begin(buffer_.data()) + length
                    );
                    buffer_.consume(length);

                    handle_line(line);
                    do_read();
                } else {
                    on_disconnect();
                }
            });
    }

    void handle_line(const std::string& line) {
        try {
            auto j = nlohmann::json::parse(line);
            std::string op = j.value("op", std::string());
            nlohmann::json data =
                j.contains("data") ? j["data"] : nlohmann::json::object();

            if (state_ == State::Unauthenticated) {
                if (op == "auth.register")   handle_register(data);
                else if (op == "auth.login") handle_login(data);
                else send_op("auth.error",
                             { {"reason", "You must log in first."} });
            } else { // Authenticated
                if      (op == "message.create") handle_message_create(data);
                else if (op == "message.update") handle_message_update(data);
                else if (op == "message.delete") handle_message_delete(data);
                else if (op == "reaction.toggle") handle_reaction_toggle(data);
                else if (op == "channel.select") handle_channel_select(data);
                else if (op == "channel.read")   handle_channel_read(data);
                else if (op == "server.create")  handle_server_create(data);
                else if (op == "server.join")    handle_server_join(data);
                else if (op == "channel.create") handle_channel_create(data);
                else if (op == "server.delete")  handle_server_delete(data);
                else if (op == "channel.delete") handle_channel_delete(data);
                else if (op == "profile.update") handle_profile_update(data);
                else if (op == "user.profile")   handle_user_profile(data);
                else if (op == "friend.request") handle_friend_request(data);
                else if (op == "friend.accept")  handle_friend_accept(data);
                else if (op == "friend.remove")  handle_friend_remove(data);
                else if (op == "friend.list")    send_friend_list();
                else if (op == "dm.open")        handle_dm_open(data);
                else if (op == "dm.list")        send_dm_list();
                else if (op == "search.messages") handle_search(data);
                else if (op == "message.pin")     handle_pin(data);
                else if (op == "message.unpin")   handle_unpin(data);
                else if (op == "pins.list")       handle_pins_list(data);
                else if (op == "members.list")    handle_members_list(data);
                else if (op == "message.forward") handle_message_forward(data);
                else if (op == "presence.list")   handle_presence_list(data);
                else if (op == "typing.start")    handle_typing_start(data);
                else if (op == "status.update")   handle_status_update(data);
                else if (op == "channel.history_more") handle_channel_history_more(data);
                else if (op == "server.leave")    handle_server_leave(data);
                else if (op == "server.rename")   handle_server_rename(data);
                else if (op == "channel.rename")  handle_channel_rename(data);
            }
        } catch (const std::exception& e) {
            utils::Logger::instance().warning(
                std::string("[Connection] Gói tin lỗi: ") + e.what());
        }
    }

    // ── Xác thực ─────────────────────────────────────────────────
    void handle_register(const nlohmann::json& data) {
        std::string username     = data.value("username", std::string());
        std::string email        = data.value("email", std::string());
        std::string password     = data.value("password", std::string());
        std::string display_name = data.value("display_name", std::string());

        auto rec = user_handler_.register_user(username, email, password, display_name);
        if (rec) on_auth_success(*rec);
        else send_op("auth.error",
                     { {"reason", "Registration failed (username/email already taken or invalid data)."} });
    }

    void handle_login(const nlohmann::json& data) {
        std::string username = data.value("username", std::string());
        std::string password = data.value("password", std::string());

        auto rec = user_handler_.authenticate(username, password);
        if (rec) on_auth_success(*rec);
        else send_op("auth.error",
                     { {"reason", "Incorrect username or password."} });
    }

    void on_auth_success(const db::UserRecord& rec) {
        state_        = State::Authenticated;
        user_id_      = rec.id;
        username_     = rec.username;
        display_name_ = rec.display_name;
        avatar_url_   = rec.avatar_url;
        bio_          = rec.bio;
        status_       = rec.status.empty() ? "online" : rec.status;

        // Đảm bảo user luôn thuộc server mặc định (kể cả tài khoản cũ
        // được tạo trước khi có tính năng server/channel).
        db_.add_member(db_.default_server_id(), user_id_);

        send_op("auth.ok", {
            {"user_id",      rec.id},
            {"username",     rec.username},
            {"display_name", rec.display_name},
            {"avatar_url",   rec.avatar_url},
            {"bio",          rec.bio},
            {"status",       status_}
        });
        send_ready();
    }

    // ── Danh sách server + channel ───────────────────────────────
    void send_ready() {
        nlohmann::json servers = nlohmann::json::array();
        for (const auto& s : db_.servers_for_user(user_id_)) {
            nlohmann::json channels = nlohmann::json::array();
            for (const auto& c : db_.channels_for_server(s.id)) {
                channels.push_back({
                    {"id", c.id}, {"name", c.name}, {"server_id", c.server_id}
                });
            }
            servers.push_back({
                {"id", s.id}, {"name", s.name}, {"owner_id", s.owner_id},
                {"channels", channels}
            });
        }
        send_op("ready", {
            {"servers", servers},
            {"avatar_url", avatar_url_}
        });
        send_unread_state();   // [M6] gửi kèm số chưa đọc / mention
    }

    // ── Chọn channel + lịch sử ───────────────────────────────────
    void handle_channel_select(const nlohmann::json& data) {
        uint32_t channel_id = data.value("channel_id", 0u);
        uint32_t server_id  = db_.channel_server_id(channel_id);
        // [M6-6B] Kênh thường: phải là thành viên server. Kênh DM (server_id=0):
        // phải là 1 trong 2 người tham gia.
        bool allowed = (server_id != 0 && db_.is_member(user_id_, server_id))
                    || (server_id == 0 && db_.is_dm_participant(user_id_, channel_id));
        if (!allowed) {
            send_error("You don't have access to this channel.");
            return;
        }
        current_channel_id_ = channel_id;

        auto fetched = db_.recent_messages(channel_id, 51);
        bool has_more = fetched.size() > 50;
        if (has_more) fetched.erase(fetched.begin());

        nlohmann::json msgs = nlohmann::json::array();
        for (const auto& m : fetched) {
            msgs.push_back(message_to_json(m));
        }
        send_op("channel.history",
                { {"channel_id", channel_id}, {"messages", msgs}, {"has_more", has_more} });
    }

    // Nạp thêm lịch sử cũ hơn trước before_id.
    void handle_channel_history_more(const nlohmann::json& data) {
        uint32_t channel_id = data.value("channel_id", 0u);
        uint32_t before_id  = data.value("before_id", 0u);
        uint32_t server_id  = 0;
        if (before_id == 0 || !can_access(channel_id, server_id)) return;

        auto fetched = db_.recent_messages(channel_id, 51, before_id);
        bool has_more = fetched.size() > 50;
        if (has_more) fetched.erase(fetched.begin());

        nlohmann::json msgs = nlohmann::json::array();
        for (const auto& m : fetched) {
            msgs.push_back(message_to_json(m));
        }
        send_op("channel.history_more",
                { {"channel_id", channel_id}, {"messages", msgs}, {"has_more", has_more} });
    }

    // [Typing] Báo người dùng đang gõ cho các client khác đang xem cùng channel.
    void handle_typing_start(const nlohmann::json& data) {
        uint32_t channel_id = data.value("channel_id", 0u);
        uint32_t server_id  = 0;
        if (channel_id == 0 || !can_access(channel_id, server_id)) return;
        nlohmann::json env;
        env["op"] = "typing.start";
        env["data"] = {
            {"channel_id", channel_id},
            {"user_id",    user_id_},
            {"username",   display_name_.empty() ? username_ : display_name_}
        };
        std::string payload = env.dump(-1, ' ', false,
                                       nlohmann::json::error_handler_t::replace) + "\n";
        for (auto& conn : connections_) {
            if (conn.get() != this && conn->is_viewing(channel_id))
                conn->deliver(payload);
        }
    }

    // [Presence] Cập nhật trạng thái: online | idle | dnd | invisible
    void handle_status_update(const nlohmann::json& data) {
        std::string st = data.value("status", std::string("online"));
        if (st != "online" && st != "idle" && st != "dnd" && st != "invisible")
            st = "online";
        status_ = st;
        db_.update_user_status(user_id_, st);
        send_op("status.ok", { {"status", status_} });
    }

    // [M6] Đánh dấu đã đọc channel tới 1 message id (hỗ trợ cả kênh server lẫn DM).
    void handle_channel_read(const nlohmann::json& data) {
        uint32_t channel_id = data.value("channel_id", 0u);
        uint32_t last_id    = data.value("last_read_msg_id", 0u);
        uint32_t server_id  = 0;
        if (!can_access(channel_id, server_id)) return;
        db_.mark_channel_read(user_id_, channel_id, last_id);
    }

    // [M6] Gửi số tin chưa đọc + mention của mọi channel cho client.
    void send_unread_state() {
        nlohmann::json arr = nlohmann::json::array();
        for (const auto& u : db_.unread_counts(user_id_)) {
            arr.push_back({
                {"channel_id", u.channel_id},
                {"unread",     u.unread},
                {"mentions",   u.mentions}
            });
        }
        send_op("unread.state", { {"channels", arr} });
    }

    // ── [M6-6B] Bạn bè ───────────────────────────────────────────
    void handle_friend_request(const nlohmann::json& data) {
        std::string username = data.value("username", std::string());
        auto target = db_.find_user(username);
        if (!target || target->id == user_id_) { send_error("User not found."); return; }
        db_.send_friend_request(user_id_, target->id);
        send_friend_list();
        notify_friend_list(target->id);
    }
    void handle_friend_accept(const nlohmann::json& data) {
        uint32_t other = data.value("user_id", 0u);
        if (other == 0) return;
        if (db_.accept_friend_request(user_id_, other)) {
            send_friend_list();
            notify_friend_list(other);
        }
    }
    void handle_friend_remove(const nlohmann::json& data) {
        uint32_t other = data.value("user_id", 0u);
        if (other == 0) return;
        db_.remove_friend(user_id_, other);
        send_friend_list();
        notify_friend_list(other);
    }
    void send_friend_list() {
        nlohmann::json arr = nlohmann::json::array();
        for (const auto& f : db_.friends_of(user_id_)) {
            arr.push_back({
                {"user_id",      f.user_id},
                {"username",     f.username},
                {"display_name", f.display_name},
                {"avatar_url",   f.avatar_url},
                {"status",       f.status},
                {"incoming",     f.incoming}
            });
        }
        send_op("friend.list", { {"friends", arr} });
    }
    void notify_friend_list(uint32_t uid) {
        for (auto& conn : connections_) conn->send_friend_list_if(uid);
    }

    // ── [M6-6B] DM ───────────────────────────────────────────────
    void handle_dm_open(const nlohmann::json& data) {
        uint32_t other = data.value("user_id", 0u);
        if (other == 0 || other == user_id_) return;
        auto prof = db_.get_user_profile(other);
        if (!prof) { send_error("User not found."); return; }
        uint32_t ch = db_.open_dm(user_id_, other);
        send_op("dm.opened", {
            {"channel_id", ch},
            {"other_user", {
                {"user_id",      prof->id},
                {"username",     prof->username},
                {"display_name", prof->display_name},
                {"avatar_url",   prof->avatar_url}
            }}
        });
        send_dm_list();
        notify_dm_list(other);
    }
    void send_dm_list() {
        nlohmann::json arr = nlohmann::json::array();
        for (const auto& d : db_.dm_channels_for(user_id_)) {
            arr.push_back({
                {"channel_id",   d.channel_id},
                {"user_id",      d.other_id},
                {"username",     d.other_username},
                {"display_name", d.other_display_name},
                {"avatar_url",   d.other_avatar_url}
            });
        }
        send_op("dm.list", { {"dms", arr} });
    }
    void notify_dm_list(uint32_t uid) {
        for (auto& conn : connections_) conn->send_dm_list_if(uid);
    }

    // ── [M7] Kiểm tra quyền xem channel (server thường hoặc DM) ──
    bool can_access(uint32_t channel_id, uint32_t& server_id_out) {
        server_id_out = db_.channel_server_id(channel_id);
        return (server_id_out != 0 && db_.is_member(user_id_, server_id_out))
            || (server_id_out == 0 && db_.is_dm_participant(user_id_, channel_id));
    }

    // ── [M7] Tìm kiếm tin nhắn ──────────────────────────────────
    void handle_search(const nlohmann::json& data) {
        std::string query    = data.value("query", std::string());
        std::string scope    = data.value("scope", std::string("all"));
        uint32_t    scope_id = data.value("scope_id", 0u);
        uint32_t    before_id= data.value("before_id", 0u);
        const int   limit    = 25;
        nlohmann::json arr = nlohmann::json::array();
        for (const auto& h : db_.search_messages(user_id_, query, scope, scope_id,
                                                 before_id, limit + 1)) {
            arr.push_back({
                {"id", h.id}, {"channel_id", h.channel_id}, {"server_id", h.server_id},
                {"channel_name", h.channel_name}, {"author_name", h.author_name},
                {"content", h.content}, {"created_at", h.created_at}
            });
        }
        bool has_more = arr.size() > static_cast<size_t>(limit);
        if (has_more) arr.erase(arr.begin() + limit);
        send_op("search.results",
                { {"query", query}, {"results", arr}, {"has_more", has_more} });
    }

    // ── [M7] Ghim / bỏ ghim ─────────────────────────────────────
    void handle_pin(const nlohmann::json& data) {
        uint32_t channel_id = data.value("channel_id", 0u);
        uint32_t message_id = data.value("message_id", 0u);
        uint32_t server_id  = 0;
        if (!can_access(channel_id, server_id)) return;
        if (db_.message_channel(message_id) != channel_id) return;
        uint32_t ts = static_cast<uint32_t>(
            std::chrono::duration_cast<std::chrono::seconds>(
                std::chrono::system_clock::now().time_since_epoch()).count());
        db_.pin_message(channel_id, message_id, user_id_, ts);
        broadcast_to_channel(channel_id, "pins.changed", { {"channel_id", channel_id} });
    }
    void handle_unpin(const nlohmann::json& data) {
        uint32_t channel_id = data.value("channel_id", 0u);
        uint32_t message_id = data.value("message_id", 0u);
        uint32_t server_id  = 0;
        if (!can_access(channel_id, server_id)) return;
        db_.unpin_message(channel_id, message_id);
        broadcast_to_channel(channel_id, "pins.changed", { {"channel_id", channel_id} });
    }
    void handle_pins_list(const nlohmann::json& data) {
        uint32_t channel_id = data.value("channel_id", 0u);
        uint32_t server_id  = 0;
        if (!can_access(channel_id, server_id)) return;
        nlohmann::json arr = nlohmann::json::array();
        for (const auto& m : db_.pins_for(channel_id))
            arr.push_back(message_to_json(m));
        send_op("pins.list", { {"channel_id", channel_id}, {"pins", arr} });
    }

    // [Presence] Thành viên đang online của 1 server.
    void handle_presence_list(const nlohmann::json& data) {
        uint32_t server_id = data.value("server_id", 0u);
        if (!db_.is_member(user_id_, server_id)) return;
        // Tập user_id đang có kết nối đã xác thực (bỏ qua trạng thái invisible).
        std::unordered_map<uint32_t, std::string> online;
        for (auto& c : connections_) {
            if (c->is_authenticated() && c->status() != "invisible") {
                online[c->user_id()] = c->status().empty() ? "online" : c->status();
            }
        }
        nlohmann::json arr = nlohmann::json::array();
        for (const auto& m : db_.members_of(server_id)) {
            auto it = online.find(m.id);
            if (it != online.end()) {
                arr.push_back({
                    {"user_id", m.id}, {"username", m.username},
                    {"display_name", m.display_name}, {"avatar_url", m.avatar_url},
                    {"bio", m.bio}, {"status", it->second}
                });
            }
        }
        send_op("presence.list", { {"server_id", server_id}, {"members", arr} });
    }

    // [Polish] Danh sách thành viên server (cho @-autocomplete + danh sách offline).
    void handle_members_list(const nlohmann::json& data) {
        uint32_t server_id = data.value("server_id", 0u);
        if (!db_.is_member(user_id_, server_id)) return;
        nlohmann::json arr = nlohmann::json::array();
        for (const auto& m : db_.members_of(server_id))
            arr.push_back({
                {"user_id", m.id}, {"username", m.username},
                {"display_name", m.display_name}, {"avatar_url", m.avatar_url},
                {"bio", m.bio}, {"status", m.status}
            });
        send_op("members.list", { {"server_id", server_id}, {"members", arr} });
    }

    // [Forward] Chuyển tiếp 1 tin nhắn sang channel/DM khác.
    void handle_message_forward(const nlohmann::json& data) {
        uint32_t src_id    = data.value("message_id", 0u);
        uint32_t target_ch = data.value("target_channel_id", 0u);
        uint32_t s1 = 0, s2 = 0;

        // Phải xem được cả nguồn lẫn đích.
        uint32_t src_ch = db_.message_channel(src_id);
        if (src_ch == 0 || !can_access(src_ch, s1)) return;
        if (!can_access(target_ch, s2)) return;

        auto src = db_.message_by_id(src_id);
        if (!src || src->deleted) return;
        if (src->content.empty() && src->attachments.empty()) return;

        // Giữ nguồn gốc nếu tin nguồn vốn cũng là forward.
        std::string origin = src->forwarded_from.empty()
                             ? src->author_name : src->forwarded_from;

        uint32_t ts = static_cast<uint32_t>(
            std::chrono::duration_cast<std::chrono::seconds>(
                std::chrono::system_clock::now().time_since_epoch()).count());
        uint32_t new_id = db_.insert_message(target_ch, user_id_, src->content, ts, 0);
        db_.set_forwarded_from(new_id, origin);
        for (const auto& a : src->attachments)
            db_.add_attachment(new_id, a.url, a.kind, a.filename, a.size);

        db::MessageRecord rec;
        rec.id             = new_id;
        rec.channel_id     = target_ch;
        rec.author_id      = user_id_;
        rec.author_name    = display_name_.empty() ? username_ : display_name_;
        rec.avatar_url     = avatar_url_;
        rec.content        = src->content;
        rec.created_at     = ts;
        rec.forwarded_from = origin;
        rec.attachments    = src->attachments;

        nlohmann::json env;
        env["op"]   = "message.create";
        env["data"] = message_to_json(rec);
        std::string payload = env.dump(-1, ' ', false,
                                       nlohmann::json::error_handler_t::replace) + "\n";
        for (auto& conn : connections_)
            if (conn->is_viewing(target_ch)) conn->deliver(payload);

        // Báo unread cho thành viên/đối phương không đang xem.
        std::unordered_set<uint32_t> members = (s2 != 0)
            ? db_.member_ids(s2)
            : db_.dm_participant_ids(target_ch);
        nlohmann::json activity = { {"channel_id", target_ch} };
        for (auto& conn : connections_)
            conn->notify_activity_if(members, target_ch, activity);
    }

    // ── Gửi tin nhắn ─────────────────────────────────────────────
    void handle_message_create(const nlohmann::json& data) {
        uint32_t channel_id  = data.value("channel_id", 0u);
        std::string content  = data.value("content", std::string());
        uint32_t reply_to_id = data.value("reply_to_id", 0u);

        // Mảng đính kèm (có thể rỗng).
        nlohmann::json atts = data.contains("attachments") && data["attachments"].is_array()
            ? data["attachments"] : nlohmann::json::array();

        // Cho phép tin chỉ có ảnh (content rỗng nhưng có đính kèm).
        if (content.empty() && atts.empty()) return;

        uint32_t server_id = db_.channel_server_id(channel_id);
        // [M6-6B] Cho phép đăng ở kênh thường (thành viên server) hoặc kênh DM.
        bool can_post = (server_id != 0 && db_.is_member(user_id_, server_id))
                     || (server_id == 0 && db_.is_dm_participant(user_id_, channel_id));
        if (!can_post) {
            send_error("You can't post in this channel.");
            return;
        }
        if (content.size() > chatties::MAX_MESSAGE_LENGTH) {
            content = content.substr(0, chatties::MAX_MESSAGE_LENGTH);
        }

        // Chỉ cho phép reply tới tin nhắn thuộc đúng channel hiện tại.
        if (reply_to_id != 0 && db_.message_channel(reply_to_id) != channel_id) {
            reply_to_id = 0;
        }

        uint32_t ts = static_cast<uint32_t>(
            std::chrono::duration_cast<std::chrono::seconds>(
                std::chrono::system_clock::now().time_since_epoch()).count());

        uint32_t id = db_.insert_message(channel_id, user_id_, content, ts, reply_to_id);

        db::MessageRecord rec;
        rec.id          = id;
        rec.channel_id  = channel_id;
        rec.author_id   = user_id_;
        rec.author_name = display_name_.empty() ? username_ : display_name_;
        rec.avatar_url  = avatar_url_;
        rec.content     = content;
        rec.created_at  = ts;
        rec.reply_to_id = reply_to_id;
        if (reply_to_id != 0) {
            db_.reply_preview(reply_to_id, rec.reply_username, rec.reply_excerpt);
        }

        // Lưu các đính kèm (tối đa 10) rồi gắn vào record để broadcast.
        int n = 0;
        for (const auto& a : atts) {
            if (++n > 10) break;
            db::AttachmentRecord ar;
            ar.url      = a.value("url", std::string());
            ar.kind     = a.value("kind", std::string("file"));
            ar.filename = a.value("filename", std::string());
            ar.size     = a.value("size", 0u);
            if (ar.url.empty()) continue;
            db_.add_attachment(id, ar.url, ar.kind, ar.filename, ar.size);
            rec.attachments.push_back(ar);
        }

        // [M6] Phân tích @mention và lưu vào bảng mentions.
        std::unordered_set<uint32_t> mentioned;
        {
            bool everyone = false;
            for (size_t i = 0; i < content.size(); ++i) {
                if (content[i] != '@') continue;
                size_t k = i + 1;
                while (k < content.size() &&
                       (std::isalnum(static_cast<unsigned char>(content[k])) ||
                        content[k] == '_'))
                    ++k;
                if (k == i + 1) continue;              // '@' đơn lẻ
                std::string name = content.substr(i + 1, k - i - 1);
                i = k - 1;
                if (name == "everyone" || name == "here") { everyone = true; continue; }
                if (auto uid = db_.resolve_member(server_id, name))
                    mentioned.insert(*uid);
            }
            if (everyone)
                for (uint32_t uid : db_.member_ids(server_id)) mentioned.insert(uid);
            for (uint32_t uid : mentioned) db_.add_mention(id, uid);
        }

        utils::Logger::instance().info(
            "[Message] ch" + std::to_string(channel_id) + " " +
            display_name_ + ": " + content);

        nlohmann::json mjson = message_to_json(rec);
        {
            nlohmann::json marr = nlohmann::json::array();
            for (uint32_t uid : mentioned) marr.push_back(uid);
            mjson["mentions"] = marr;      // [M6] danh sách user bị nhắc
        }

        nlohmann::json env;
        env["op"]   = "message.create";
        env["data"] = mjson;
        std::string payload = env.dump(-1, ' ', false,
                                       nlohmann::json::error_handler_t::replace) + "\n";

        // Chỉ gửi cho client đang xem đúng channel này.
        for (auto& conn : connections_) {
            if (conn->is_viewing(channel_id)) {
                conn->deliver(payload);
            }
        }

        // [M6] Báo unread + mention cho thành viên KHÔNG đang xem channel.
        {
            // Kênh thường: thành viên server. Kênh DM: 2 người tham gia.
            std::unordered_set<uint32_t> members = (server_id != 0)
                ? db_.member_ids(server_id)
                : db_.dm_participant_ids(channel_id);
            nlohmann::json activity = { {"channel_id", channel_id} };
            nlohmann::json ping = {
                {"channel_id",  channel_id},
                {"server_id",   server_id},
                {"message_id",  id},
                {"author_name", display_name_}
            };
            for (auto& conn : connections_) {
                conn->notify_activity_if(members, channel_id, activity);
                if (!mentioned.empty())
                    conn->notify_mention_if(mentioned, channel_id, ping);
            }
        }
    }

    // Phát 1 sự kiện tới mọi client đang xem channel.
    void broadcast_to_channel(uint32_t channel_id, const std::string& op,
                              const nlohmann::json& data) {
        nlohmann::json env;
        env["op"]   = op;
        env["data"] = data;
        std::string payload = env.dump(-1, ' ', false,
                                       nlohmann::json::error_handler_t::replace) + "\n";
        for (auto& conn : connections_) {
            if (conn->is_viewing(channel_id)) conn->deliver(payload);
        }
    }

    void handle_message_update(const nlohmann::json& data) {
        uint32_t id         = data.value("message_id", 0u);
        std::string content = data.value("content", std::string());
        if (id == 0 || content.empty()) return;
        if (db_.message_author(id) != user_id_) {
            send_error("You can't edit another user's message.");
            return;
        }
        if (content.size() > chatties::MAX_MESSAGE_LENGTH) {
            content = content.substr(0, chatties::MAX_MESSAGE_LENGTH);
        }
        uint32_t ts = static_cast<uint32_t>(
            std::chrono::duration_cast<std::chrono::seconds>(
                std::chrono::system_clock::now().time_since_epoch()).count());

        db_.update_message(id, content, ts);
        uint32_t channel_id = db_.message_channel(id);
        broadcast_to_channel(channel_id, "message.update",
            { {"id", id}, {"content", content}, {"edited_at", ts} });
    }

    void handle_message_delete(const nlohmann::json& data) {
        uint32_t id = data.value("message_id", 0u);
        if (id == 0) return;
        if (db_.message_author(id) != user_id_) {
            send_error("You can't delete another user's message.");
            return;
        }
        uint32_t channel_id = db_.message_channel(id);
        db_.delete_message(id);
        broadcast_to_channel(channel_id, "message.delete", { {"id", id} });
    }

    void handle_reaction_toggle(const nlohmann::json& data) {
        uint32_t id      = data.value("message_id", 0u);
        std::string emoji = data.value("emoji", std::string());
        if (id == 0 || emoji.empty()) return;

        uint32_t channel_id = db_.message_channel(id);
        uint32_t server_id  = 0;
        // [Fix] Cho phép reaction ở cả kênh server lẫn DM (server_id = 0).
        if (!can_access(channel_id, server_id)) {
            send_error("You don't have access to this channel.");
            return;
        }

        // Bật/tắt reaction của user này.
        if (db_.reaction_exists(id, user_id_, emoji))
            db_.remove_reaction(id, user_id_, emoji);
        else
            db_.add_reaction(id, user_id_, emoji);

        broadcast_to_channel(channel_id, "reaction.update", {
            {"message_id", id},
            {"reactions",  reactions_to_json(db_.reactions_for(id))}
        });
    }

    void handle_profile_update(const nlohmann::json& data) {
        std::string display_name = data.contains("display_name")
            ? data.value("display_name", std::string())
            : display_name_;
        std::string bio = data.contains("bio")
            ? data.value("bio", std::string())
            : bio_;
        std::string avatar_url = data.contains("avatar_url")
            ? data.value("avatar_url", std::string())
            : avatar_url_;
        if (db_.update_user_profile(user_id_, display_name, bio, avatar_url)) {
            display_name_ = display_name;
            bio_ = bio;
            avatar_url_ = avatar_url;
            send_op("profile.ok", {
                {"display_name", display_name},
                {"bio", bio},
                {"avatar_url", avatar_url}
            });
        } else {
            send_error("Unable to update profile.");
        }
    }

    void handle_user_profile(const nlohmann::json& data) {
        uint32_t target_user_id = data.value("user_id", 0u);
        if (target_user_id == 0) {
            send_error("Invalid user_id.");
            return;
        }
        auto profile = db_.get_user_profile(target_user_id);
        if (!profile) {
            send_error("User not found.");
            return;
        }
        send_op("user.profile", {
            {"user_id", profile->id},
            {"username", profile->username},
            {"display_name", profile->display_name},
            {"avatar_url", profile->avatar_url},
            {"bio", profile->bio},
            {"status", profile->status}
        });
    }

    // ── Tạo / tham gia server, tạo channel ───────────────────────
    void handle_server_create(const nlohmann::json& data) {
        std::string name = data.value("name", std::string());
        if (name.empty() || name.size() > chatties::MAX_SERVER_NAME_LENGTH) {
            send_error("Invalid server name."); return;
        }

        uint32_t sid = db_.create_server(name, user_id_);
        db_.create_channel(sid, "general");
        db_.add_member(sid, user_id_);
        auto members = db_.member_ids(sid);
        for (auto& conn : connections_) conn->refresh_ready_if_user_in(members);
    }

    void handle_server_join(const nlohmann::json& data) {
        uint32_t server_id = data.value("server_id", 0u);
        if (server_id == 0) { send_error("Invalid server_id."); return; }
        if (!db_.server_exists(server_id)) { send_error("Server does not exist."); return; }
        if (db_.is_member(user_id_, server_id)) { send_ready(); return; }
        db_.add_member(server_id, user_id_);
        auto members = db_.member_ids(server_id);
        for (auto& conn : connections_) conn->refresh_ready_if_user_in(members);
    }

    void handle_channel_create(const nlohmann::json& data) {
        uint32_t server_id = data.value("server_id", 0u);
        std::string name   = data.value("name", std::string());
        if (server_id == 0
                || name.empty()
                || name.size() > chatties::MAX_CHANNEL_NAME_LENGTH
                || !db_.is_member(user_id_, server_id)) {
            send_error("Cannot create channel.");
            return;
        }
        db_.create_channel(server_id, name);
        auto members = db_.member_ids(server_id);
        for (auto& conn : connections_) conn->refresh_ready_if_user_in(members);
    }

    // [Delete] Xóa server — chỉ chủ sở hữu.
    void handle_server_delete(const nlohmann::json& data) {
        uint32_t server_id = data.value("server_id", 0u);
        if (server_id == 0) return;
        if (db_.server_owner(server_id) != user_id_) {
            send_error("Only the server owner can delete it.");
            return;
        }
        // Lưu thành viên TRƯỚC khi xóa để còn refresh danh sách của họ.
        auto members = db_.member_ids(server_id);
        db_.delete_server(server_id);
        for (auto& conn : connections_) conn->refresh_ready_if_user_in(members);
    }

    // [Delete] Xóa channel — chỉ chủ sở hữu server.
    void handle_channel_delete(const nlohmann::json& data) {
        uint32_t channel_id = data.value("channel_id", 0u);
        if (channel_id == 0) return;
        uint32_t server_id = db_.channel_server_id(channel_id);
        if (server_id == 0 || db_.server_owner(server_id) != user_id_) {
            send_error("Only the server owner can delete channels.");
            return;
        }
        auto members = db_.member_ids(server_id);
        db_.delete_channel(channel_id);
        for (auto& conn : connections_) conn->refresh_ready_if_user_in(members);
    }

    // Rời server (dành cho thành viên không phải chủ server).
    void handle_server_leave(const nlohmann::json& data) {
        uint32_t server_id = data.value("server_id", 0u);
        if (server_id == 0) return;
        if (server_id == db_.default_server_id()) {
            send_error("Cannot leave the default Chatties server.");
            return;
        }
        if (db_.server_owner(server_id) == user_id_) {
            send_error("Server owner cannot leave — delete the server instead.");
            return;
        }
        db_.remove_member(server_id, user_id_);
        send_ready();
    }

    // Đổi tên server — chỉ chủ sở hữu.
    void handle_server_rename(const nlohmann::json& data) {
        uint32_t server_id = data.value("server_id", 0u);
        std::string name   = data.value("name", std::string());
        if (server_id == 0 || name.empty() || name.size() > chatties::MAX_SERVER_NAME_LENGTH) {
            send_error("Invalid server name.");
            return;
        }
        if (db_.server_owner(server_id) != user_id_) {
            send_error("Only the server owner can rename it.");
            return;
        }
        if (db_.rename_server(server_id, name)) {
            auto members = db_.member_ids(server_id);
            for (auto& conn : connections_) conn->refresh_ready_if_user_in(members);
        }
    }

    // Đổi tên channel — chỉ chủ sở hữu server.
    void handle_channel_rename(const nlohmann::json& data) {
        uint32_t channel_id = data.value("channel_id", 0u);
        std::string name    = data.value("name", std::string());
        if (channel_id == 0 || name.empty() || name.size() > chatties::MAX_CHANNEL_NAME_LENGTH) {
            send_error("Invalid channel name.");
            return;
        }
        uint32_t server_id = db_.channel_server_id(channel_id);
        if (server_id == 0 || db_.server_owner(server_id) != user_id_) {
            send_error("Only the server owner can rename channels.");
            return;
        }
        if (db_.rename_channel(channel_id, name)) {
            auto members = db_.member_ids(server_id);
            for (auto& conn : connections_) conn->refresh_ready_if_user_in(members);
        }
    }

    static nlohmann::json reactions_to_json(const std::vector<db::ReactionCount>& rs) {
        nlohmann::json arr = nlohmann::json::array();
        for (const auto& r : rs) {
            arr.push_back({ {"emoji", r.emoji}, {"count", r.count} });
        }
        return arr;
    }

    static nlohmann::json attachments_to_json(const std::vector<db::AttachmentRecord>& as) {
        nlohmann::json arr = nlohmann::json::array();
        for (const auto& a : as) {
            arr.push_back({
                {"url", a.url}, {"kind", a.kind},
                {"filename", a.filename}, {"size", a.size}
            });
        }
        return arr;
    }

    nlohmann::json message_to_json(const db::MessageRecord& m) {
        return {
            {"id",             m.id},
            {"channel_id",     m.channel_id},
            {"author_id",      m.author_id},
            {"username",       m.author_name},
            {"avatar_url",     m.avatar_url},
            {"content",        m.content},
            {"timestamp",      m.created_at},
            {"reply_to_id",    m.reply_to_id},
            {"reply_username", m.reply_username},
            {"reply_excerpt",  m.reply_excerpt},
            {"edited_at",      m.edited_at},
            {"deleted",        m.deleted},
            {"forwarded_from", m.forwarded_from},
            {"reactions",      reactions_to_json(m.reactions)},
            {"attachments",    attachments_to_json(m.attachments)}
        };
    }

    void do_write() {
        auto self = shared_from_this();
        asio::async_write(socket_, asio::buffer(write_queue_.front()),
            [this, self](std::error_code ec, std::size_t) {
                if (!ec) {
                    write_queue_.pop_front();
                    if (!write_queue_.empty()) {
                        do_write();
                    }
                } else {
                    write_queue_.clear();
                    on_disconnect();
                }
            });
    }

    void on_disconnect() {
        if (disconnected_) return;
        disconnected_ = true;
        boost::system::error_code ec;
        socket_.close(ec);
        utils::Logger::instance().info("[Connection] Client ngắt kết nối.");
        connections_.erase(
            std::remove_if(connections_.begin(), connections_.end(),
                [this](const std::shared_ptr<Connection>& c) {
                    return c.get() == this;
                }),
            connections_.end());
    }

    asio::ip::tcp::socket socket_;
    asio::streambuf buffer_;
    std::deque<std::string> write_queue_;
    bool disconnected_ = false;
    std::vector<std::shared_ptr<Connection>>& connections_;
    db::Database& db_;
    UserHandler&  user_handler_;

    State       state_              = State::Unauthenticated;
    uint32_t    user_id_            = 0;
    uint32_t    current_channel_id_ = 0;
    std::string username_;
    std::string display_name_;
    std::string avatar_url_;
    std::string bio_;
    std::string status_ = "online";
};

// ─── AsioServer ────────────────────────────────────────────────────────────
AsioServer::AsioServer(const std::string& host, uint16_t port,
                       db::Database& db)
    : db_(db)
    , user_handler_(db_)
    , host_(host)
    , port_(port)
    , running_(false)
{
    utils::Logger::instance().info(
        "[AsioServer] Khởi tạo tại " + host + ":" + std::to_string(port));
}

AsioServer::~AsioServer() {
    stop();
}

void AsioServer::start() {
    try {
        asio::ip::tcp::endpoint endpoint(
            asio::ip::make_address(host_), port_);
        acceptor_ = std::make_unique<asio::ip::tcp::acceptor>(
            io_context_, endpoint);
        running_ = true;
        utils::Logger::instance().info(
            "[AsioServer] Đang lắng nghe cổng " + std::to_string(port_));
        accept_connection();
    } catch (const std::exception& e) {
        utils::Logger::instance().critical(
            "[AsioServer] Không thể khởi động: " + std::string(e.what()));
        throw;
    }
}

void AsioServer::stop() {
    if (running_) {
        running_ = false;
        io_context_.stop();
        utils::Logger::instance().info("[AsioServer] Đã dừng.");
    }
}

void AsioServer::run() {
    utils::Logger::instance().info("[AsioServer] Vòng lặp bắt đầu chạy.");
    io_context_.run();
}

void AsioServer::accept_connection() {
    acceptor_->async_accept(
        [this](std::error_code ec, asio::ip::tcp::socket socket) {
            if (!ec && running_) {
                auto conn = std::make_shared<Connection>(
                    std::move(socket), connections_, db_, user_handler_);
                connections_.push_back(conn);
                conn->start();
            }
            if (running_) {
                accept_connection();
            }
        });
}

} // namespace server
} // namespace chatties
