CREATE DATABASE Blog;
GO
USE Blog;
GO
CREATE TABLE Users (
	Id int PRIMARY KEY IDENTITY (1, 1),
	LoginName nvarchar(50) NOT NULL UNIQUE,
	Pswd nvarchar(200) NOT NULL,
	Rating float NOT NULL DEFAULT (0)
);
GO
CREATE TABLE Posts (
	Id int PRIMARY KEY IDENTITY (1, 1),
	IdUser int NOT NULL FOREIGN KEY REFERENCES Users(Id),
	Msg nvarchar(max) NOT NULL,
	DatePost datetime2 NOT NULL DEFAULT (SYSDATETIME()),
	Rating float NOT NULL DEFAULT (0)
);
GO
CREATE TABLE Comments (
	Id int PRIMARY KEY IDENTITY (1, 1),
	IdPost int NOT NULL FOREIGN KEY REFERENCES Posts(Id),
	IdUser int NOT NULL FOREIGN KEY REFERENCES Users(Id),
	Msg nvarchar(max) NOT NULL,
	DateComment datetime2 NOT NULL DEFAULT (SYSDATETIME()),
	Rating float NOT NULL DEFAULT (0)	
);
GO
CREATE TABLE PostRating (
	IdPost int NOT NULL FOREIGN KEY REFERENCES Posts(Id),
	IdUser int NOT NULL FOREIGN KEY REFERENCES Users(Id),
	Mark int NOT NULL,
	CONSTRAINT UQ_PostRating UNIQUE (IdPost, IdUser)
);
GO
CREATE TABLE CommentRating (
	IdComment int NOT NULL FOREIGN KEY REFERENCES Comments(Id),
	IdUser int NOT NULL FOREIGN KEY REFERENCES Users(Id),
	Mark int NOT NULL,
	CONSTRAINT UQ_CommentRating UNIQUE (IdComment, IdUser)
);
GO
SET IDENTITY_INSERT Users ON;
INSERT INTO Users (Id, LoginName, Pswd, Rating)
VALUES (1, N'User1', N'Pswd1', 4.5), (2, N'User2', N'Pswd2', 3), (3, N'User3', N'Pswd3', 0);
SET IDENTITY_INSERT Users OFF;
GO
SET IDENTITY_INSERT Posts ON;
INSERT INTO Posts (Id, IdUser, Msg, Rating)
VALUES (1, 1, N'Post_1_1', 4.5), (2, 1, N'Post_1_2', 4.5), (3, 2, N'Post_2_1', 2), (4, 2, N'Post_2_2', 4);
SET IDENTITY_INSERT Posts OFF;
GO
SET IDENTITY_INSERT Comments ON;
INSERT INTO Comments (Id, IdUser, IdPost, Msg)
VALUES (1, 3, 1, N'Message_3_1_1'), (2, 3, 2, N'Message_3_2_1'), (3, 2, 1, N'Message_2_1_1'), 
(4, 2, 2, N'Message_2_2_1'), (5, 1, 1, N'Message_1_1_1'), (6, 1, 3, N'Message_1_3_1'), 
(7, 3, 1, N'Message_3_1_2'), (8, 2, 3, N'Message_2_3_1'), (9, 1, 2, N'Message_2_2_1');
SET IDENTITY_INSERT Comments OFF;
GO
INSERT INTO PostRating (IdUser, IdPost, Mark)
VALUES (3, 1, 4), (3, 2, 5), (3, 3, 1), (3, 4, 4), (2, 1, 5), (2, 2, 4), (2, 3, 3), (2, 4, 4);
GO


/*
﻿Transactions. Database Blog
 
EN : Implement stored procedures for rating comments and posts.
AZ : Comment və postlara reytinq vermək üçün stored prosedurlar yazın.

EN : Please note that when a comment is put on the score, you need to recount the rating of the commentary and the rating of the user who wrote this comment.
AZ : Nəzərə alın ki , commentə xal verildiyi halda siz commentin və bu commenti yazan userin reytiniqini yenidən hesablamalısınız. Bu elementlər hamısı eyni bir tranzasiyada baş verməlidir.

EN : Similarly with posts. When an evaluation of the post is made, it is necessary to recalculate the rating of the post and the rating of the user who wrote this post.
AZ : Eyni ilə yuxarıda yazılanlar postlara da aiddir.
*/

-- Procedure for rating a post
CREATE OR ALTER PROCEDURE RatePost
    @IdPost INT,
    @IdUser INT,
    @Mark INT
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRANSACTION;
    BEGIN TRY
        -- 1. Eger artiq bu user hemin posdu qiymetlendiribse UPDATE et yoxdusa INSERT ele
        IF EXISTS (SELECT 1 FROM PostRating WHERE IdPost = @IdPost AND IdUser = @IdUser)
            UPDATE PostRating
            SET Mark = @Mark
            WHERE IdPost = @IdPost AND IdUser = @IdUser;
        ELSE
            INSERT INTO PostRating (IdPost, IdUser, Mark)
            VALUES (@IdPost, @IdUser, @Mark);

        -- 2. Postun ortalama ratingini yeniden hesabla
        UPDATE Posts
        SET Rating = (
            SELECT AVG(CAST(Mark AS FLOAT))
            FROM PostRating
            WHERE IdPost = @IdPost
        )
        WHERE Id = @IdPost;

        -- 3. Bu postu yazan user-in umumi ratingini yeniden hesabla
        DECLARE @AuthorId INT;
        SELECT @AuthorId = IdUser FROM Posts WHERE Id = @IdPost;

        UPDATE Users
        SET Rating = (
            SELECT ISNULL(AVG(Rating),0)
            FROM (
                SELECT Rating FROM Posts WHERE IdUser = @AuthorId
                UNION ALL
                SELECT Rating FROM Comments WHERE IdUser = @AuthorId
            ) AS R
        )
        WHERE Id = @AuthorId;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

-- Procedure for rating a comment
CREATE OR ALTER PROCEDURE RateComment
    @IdComment INT,
    @IdUser INT,
    @Mark INT
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRANSACTION;
    BEGIN TRY
        -- 1. Eger artiq bu user hemin commenti qiymetlendiribse UPDATE et, yoxdursa INSERT et
        IF EXISTS (SELECT 1 FROM CommentRating WHERE IdComment = @IdComment AND IdUser = @IdUser)
            UPDATE CommentRating
            SET Mark = @Mark
            WHERE IdComment = @IdComment AND IdUser = @IdUser;
        ELSE
            INSERT INTO CommentRating (IdComment, IdUser, Mark)
            VALUES (@IdComment, @IdUser, @Mark);

        -- 2. Commentin ortalama ratingini yeniden hesabla
        UPDATE Comments
        SET Rating = (
            SELECT AVG(CAST(Mark AS FLOAT))
            FROM CommentRating
            WHERE IdComment = @IdComment
        )
        WHERE Id = @IdComment;

        -- 3. Bu commenti yazan user-in umumi ratingini yeniden hesabla
        DECLARE @AuthorId INT;
        SELECT @AuthorId = IdUser FROM Comments WHERE Id = @IdComment;

        UPDATE Users
        SET Rating = (
            SELECT ISNULL(AVG(Rating),0)
            FROM (
                SELECT Rating FROM Posts WHERE IdUser = @AuthorId
                UNION ALL
                SELECT Rating FROM Comments WHERE IdUser = @AuthorId
            ) AS R
        )
        WHERE Id = @AuthorId;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO
-- === POST RATING TESTS ===
-- User3 Post1-e 5 bal verir (evvel 4 idi, indi deyisecek)
EXEC RatePost @IdPost = 1, @IdUser = 3, @Mark = 5;
-- User1 Post3-ü qiymetlendirir
EXEC RatePost @IdPost = 3, @IdUser = 1, @Mark = 4;
-- User2 Post2-ni 2 bal ile qiymetlendirir (evvel 4 idi, deyisir)
EXEC RatePost @IdPost = 2, @IdUser = 2, @Mark = 2;

-- === COMMENT RATING TESTS ===
-- User1 Comment1-i qiymetlendirir
EXEC RateComment @IdComment = 1, @IdUser = 1, @Mark = 4;
-- User2 Comment5-i qiymetlendirir
EXEC RateComment @IdComment = 5, @IdUser = 2, @Mark = 5;
-- User3 Comment2-ni qiymetlendirir
EXEC RateComment @IdComment = 2, @IdUser = 3, @Mark = 3;

-- === NETİCELERİ YOXLAMAQ ===
-- Postların reytinqini gor
SELECT * FROM Posts;
-- Commentlerin reytinqini gor
SELECT * FROM Comments;
-- Userlərin umumi reytinqini gor
SELECT * FROM Users;




