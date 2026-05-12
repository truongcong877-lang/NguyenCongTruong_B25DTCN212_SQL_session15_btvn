DROP DATABASE IF EXISTS mini_social_network;
CREATE DATABASE mini_social_network;
USE mini_social_network;

-- bảng users
CREATE TABLE users (
    user_id INT PRIMARY KEY AUTO_INCREMENT,
    username VARCHAR(50) UNIQUE NOT NULL,
    password VARCHAR(255) NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

-- bảng posts
CREATE TABLE posts (
    post_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT,
    content TEXT NOT NULL,
    like_count INT DEFAULT 0,
    comment_count INT DEFAULT 0,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (user_id)
    REFERENCES users(user_id)
);

-- fulltext search
CREATE FULLTEXT INDEX idx_posts_content
ON posts(content);

-- bảng comments
CREATE TABLE comments (
    comment_id INT PRIMARY KEY AUTO_INCREMENT,
    post_id INT,
    user_id INT,
    content TEXT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (post_id)
    REFERENCES posts(post_id),

    FOREIGN KEY (user_id)
    REFERENCES users(user_id)
);

-- bảng likes
CREATE TABLE likes (
    like_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT,
    post_id INT,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    UNIQUE(user_id, post_id),

    FOREIGN KEY (user_id)
    REFERENCES users(user_id),

    FOREIGN KEY (post_id)
    REFERENCES posts(post_id)
);

-- bảng friends
CREATE TABLE friends (
    friendship_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT,
    friend_id INT,
    status VARCHAR(20) DEFAULT 'pending',
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (user_id)
    REFERENCES users(user_id),

    FOREIGN KEY (friend_id)
    REFERENCES users(user_id)
);

-- bảng log
CREATE TABLE post_logs (
    log_id INT PRIMARY KEY AUTO_INCREMENT,
    post_id INT,
    post_content TEXT,
    deleted_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

-- users
INSERT INTO users(username, password, email)
VALUES
('alice', '123456', 'alice@gmail.com'),
('bob', '123456', 'bob@gmail.com'),
('charlie', '123456', 'charlie@gmail.com');

-- posts
INSERT INTO posts(user_id, content)
VALUES
(1, 'Hello from Alice'),
(2, 'Learning MySQL Trigger'),
(3, 'Database project is interesting');

-- likes
INSERT INTO likes(user_id, post_id)
VALUES
(2, 1),
(3, 1),
(1, 2);

-- comments
INSERT INTO comments(post_id, user_id, content)
VALUES
(1, 2, 'Nice post'),
(1, 3, 'Very good'),
(2, 1, 'Keep learning');

-- friends
INSERT INTO friends(user_id, friend_id, status)
VALUES
(1, 2, 'accepted'),
(1, 3, 'pending');

-- Chức năng 1: Khung nhìn Hồ sơ
create view view_user_info as (
	select user_id, username, email, created_at 
    from users
);

-- Chức năng 2: Đăng ký tài khoản
delimiter //
create procedure sp_add_user (
	in p_username VARCHAR(50),
    in p_password VARCHAR(255),
    in p_email VARCHAR(100)
)
begin
		if 
			(select 1 from users
			where username = p_username) then
			select 'Tên đã tồn tại';
        elseif
			(select 1 from users
			where email = p_email) then
			select 'Email đã tồn tại';
		else
			insert into users (username, email, password)
            values (p_username, p_email, p_password);
		end if;
     
end //

delimiter ;


-- Chức năng 3: Tự động đếm tương tác
delimiter //

-- thêm like
create trigger tg_after_like_insert
after insert on likes
for each row
begin
	update posts
    set like_count = like_count + 1
    where post_id = new.post_id;

end //

-- xoá like
create trigger tg_after_like_delete
after insert on likes
for each row
begin
	update posts
    set like_count = 
		case 
        when like_count > 0 then like_count - 1 else 0
	end
    where post_id = old.post_id;

end //

-- thêm bình luận
create trigger tg_after_comment_insert
after insert on comments
for each row
begin
	update posts
    set comment_count = comment_count + 1
    where post_id = new.post_id;

end //

-- xoá bình luận
create trigger tg_after_comment_delete
after insert on comments
for each row
begin
	update posts
    set comment_count =
    case
    when comment_count > 0 then comment_count - 1 else 0
    end
    where post_id = old.post_id;

end //

delimiter ;

-- Chức năng 4: Thống kê hoạt động
delimiter //

create procedure sp_user_activity_report ()
begin
	select u.user_id, u.username,
		count(distinct post_id) 'Tổng bài đăng',
        count(distinct like_id) 'Tổng lượt thích',
        count(distinct comment_id) 'Tổng lượt comment'
	from users u
    join posts p on u.user_id = p.user_id
    join likes l on u.user_id = l.user_id
    join comments c on u.user_id = c.user_id
    
    group by u.user_id, u.username;

end //

delimiter ;

-- Chức năng 5: Xóa tài khoản toàn vẹn
delimiter //

create procedure tg_before_friend_insert (in p_user_id int)
begin
	start transaction;
    
    -- xoá like 
    delete from likes
    where user_id = p_user_id;
    
    -- xoá like trong bài đăng
    delete from likes
    where post_id in (
		select post_id from posts 
        where user_id = p_user_id
    );
    
    -- xoá comment
    delete from comments
    where user_id = p_user_id;
    
    -- sao chép bài viết sang post_logs 
    insert into post_logs (post_id, post_content)
    select post_id, post_content
    from posts
    where user_id = p_user_id;
    
    -- xoá comment trong bài viết
    delete from comments
    where post_id in (
		select post_id from posts
        where user_id = p_user_id
    );
    
    -- xoá bạn bè
    delete from friends
    where user_id = p_user_id or
    friend_id = p_user_id;
    
    -- xoá bài viết
    delete from posts 
    where user_id = p_user_id;
    
    -- xoá tài khoản
    delete from user
    where user_id = p_user_id;
    
    commit;

end//

delimiter ;

-- Chức năng 6: Kiểm soát kết bạn 
delimiter //

create trigger tg_before_friend_insert
before insert on friends
for each row
begin
-- lỗi kết bạn với bản thân
	if new.user_id = new.user_id then
		signal sqlstate '45000'
		set message_text = 'Bạn không thể kết bạn với chính mình';
    end if;
    
-- lỗi trùng lặp dữ liệu
    if (
		select 1 from friends
		where user_id = new.user_id and friend_id = new.friend_id
    ) then
		signal sqlstate '45000'
		set message_text = 'Yêu cầu kết bạn đã được gửi đi từ trước';
    end if;
    
     if (
		select 1 from friends
		where user_id = new.friend_id and friend_id = new.user_id
    ) then
		signal sqlstate '45000'
		set message_text = 'Yêu cầu kết bạn đang chờ bạn xác nhận';
    end if;

end //

delimiter ;

-- test case 1
select * from view_user_info;

-- test case 2
call sp_add_user ('david', '123456', 'david@gmail.com');
call sp_add_user('alice', '111111', 'newalice@gmail.com');
call sp_add_user('newuser', '111111', 'alice@gmail.com');

select * from users;

-- test case 3
insert into likes(user_id, post_id)
values (2, 3);

delete from likes
where user_id = 2 and post_id = 3;

delete from likes
where user_id = 2 and post_id = 3; 

insert into comments(post_id, user_id, content)
values (3, 1, 'new comment');

delete from comments
where post_id = 3 and user_id = 1;

select * from posts;

-- test case 4
call sp_user_activity_report();

-- test case 5
call sp_delete_user(3);

select * from users;
select * from posts;
select * from comments;
select * from likes;
select * from friends;
select * from post_logs;

-- test case 6
insert into friends(user_id, friend_id)
values(1, 1);

insert into friends(user_id, friend_id)
values(1, 2);

insert into friends(user_id, friend_id)
values(2, 1);

insert into friends(user_id, friend_id)
values(2, 3);

select * from friends;