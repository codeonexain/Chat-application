package repository

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/relay/chat/internal/domain"
)

type CommunityRepo struct {
	db *pgxpool.Pool
}

func NewCommunityRepo(db *pgxpool.Pool) *CommunityRepo {
	return &CommunityRepo{db: db}
}

func (r *CommunityRepo) Create(ctx context.Context, c domain.Community) error {
	tx, err := r.db.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)
	_, err = tx.Exec(ctx, `
		INSERT INTO communities (id, name, description, owner_id, created_at)
		VALUES ($1,$2,$3,$4,$5)
	`, c.ID, c.Name, c.Description, c.OwnerID, c.CreatedAt)
	if err != nil {
		return err
	}
	_, err = tx.Exec(ctx, `
		INSERT INTO community_members (community_id, user_id, role, joined_at)
		VALUES ($1,$2,'owner',$3)
	`, c.ID, c.OwnerID, c.CreatedAt)
	if err != nil {
		return err
	}
	return tx.Commit(ctx)
}

func (r *CommunityRepo) ListForUser(ctx context.Context, userID string) ([]domain.Community, error) {
	rows, err := r.db.Query(ctx, `
		SELECT c.id, c.name, c.description, c.owner_id, c.created_at,
			cm.role,
			(SELECT COUNT(*) FROM community_members m WHERE m.community_id = c.id),
			(SELECT COUNT(*) FROM community_groups g WHERE g.community_id = c.id)
		FROM communities c
		JOIN community_members cm ON cm.community_id = c.id AND cm.user_id = $1
		ORDER BY c.created_at DESC
		LIMIT 100
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.Community, 0)
	for rows.Next() {
		var c domain.Community
		if err := rows.Scan(&c.ID, &c.Name, &c.Description, &c.OwnerID, &c.CreatedAt,
			&c.MyRole, &c.MemberCount, &c.GroupCount); err != nil {
			return nil, err
		}
		out = append(out, c)
	}
	return out, rows.Err()
}

func (r *CommunityRepo) ByID(ctx context.Context, id string) (domain.Community, error) {
	var c domain.Community
	err := r.db.QueryRow(ctx, `
		SELECT id, name, description, owner_id, created_at FROM communities WHERE id = $1
	`, id).Scan(&c.ID, &c.Name, &c.Description, &c.OwnerID, &c.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.Community{}, ErrNotFound
	}
	return c, err
}

func (r *CommunityRepo) MemberRole(ctx context.Context, communityID, userID string) (string, error) {
	var role string
	err := r.db.QueryRow(ctx, `
		SELECT role FROM community_members WHERE community_id = $1 AND user_id = $2
	`, communityID, userID).Scan(&role)
	if errors.Is(err, pgx.ErrNoRows) {
		return "", ErrNotFound
	}
	return role, err
}

func (r *CommunityRepo) Update(ctx context.Context, id, name, description string) error {
	tag, err := r.db.Exec(ctx, `
		UPDATE communities SET name = $2, description = $3 WHERE id = $1
	`, id, name, description)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

func (r *CommunityRepo) AddMember(ctx context.Context, communityID, userID, role string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO community_members (community_id, user_id, role, joined_at)
		VALUES ($1,$2,$3,$4)
		ON CONFLICT (community_id, user_id) DO UPDATE SET role = EXCLUDED.role
	`, communityID, userID, role, time.Now().UTC())
	return err
}

func (r *CommunityRepo) RemoveMember(ctx context.Context, communityID, userID string) error {
	tag, err := r.db.Exec(ctx, `
		DELETE FROM community_members WHERE community_id = $1 AND user_id = $2 AND role <> 'owner'
	`, communityID, userID)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

func (r *CommunityRepo) ListMembers(ctx context.Context, communityID string) ([]domain.CommunityMember, error) {
	rows, err := r.db.Query(ctx, `
		SELECT cm.user_id::text, cm.role, cm.joined_at,
			COALESCE(NULLIF(p.display_name, ''), NULLIF(u.display_name, ''), u.email, '')
		FROM community_members cm
		JOIN users u ON u.id = cm.user_id
		LEFT JOIN user_profiles p ON p.user_id = cm.user_id
		WHERE cm.community_id = $1
		ORDER BY CASE cm.role WHEN 'owner' THEN 0 WHEN 'admin' THEN 1 ELSE 2 END, cm.joined_at
	`, communityID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.CommunityMember, 0)
	for rows.Next() {
		var m domain.CommunityMember
		if err := rows.Scan(&m.UserID, &m.Role, &m.JoinedAt, &m.Name); err != nil {
			return nil, err
		}
		out = append(out, m)
	}
	return out, rows.Err()
}

func (r *CommunityRepo) AddGroup(ctx context.Context, communityID, conversationID string) error {
	_, err := r.db.Exec(ctx, `
		INSERT INTO community_groups (community_id, conversation_id, added_at)
		VALUES ($1,$2,$3)
		ON CONFLICT DO NOTHING
	`, communityID, conversationID, time.Now().UTC())
	return err
}

func (r *CommunityRepo) RemoveGroup(ctx context.Context, communityID, conversationID string) error {
	tag, err := r.db.Exec(ctx, `
		DELETE FROM community_groups WHERE community_id = $1 AND conversation_id = $2
	`, communityID, conversationID)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

func (r *CommunityRepo) ListGroups(ctx context.Context, communityID string) ([]domain.CommunityGroup, error) {
	rows, err := r.db.Query(ctx, `
		SELECT cg.conversation_id::text, COALESCE(c.title, 'Group'), cg.added_at
		FROM community_groups cg
		JOIN conversations c ON c.id = cg.conversation_id
		WHERE cg.community_id = $1
		ORDER BY cg.added_at DESC
	`, communityID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.CommunityGroup, 0)
	for rows.Next() {
		var g domain.CommunityGroup
		if err := rows.Scan(&g.ConversationID, &g.Title, &g.AddedAt); err != nil {
			return nil, err
		}
		out = append(out, g)
	}
	return out, rows.Err()
}
