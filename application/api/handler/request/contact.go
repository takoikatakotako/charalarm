package request

// Contact は /contact のリクエストボディ。問い合わせと、会話の不適切な返事の報告 (#378) を受ける。
type Contact struct {
	// Kind は "contact" (問い合わせ) か "report" (返事の報告)。
	Kind string `json:"kind"`
	// Email は返事をもらいたいときのメールアドレス (任意)。
	Email string `json:"email"`
	// Message はユーザーが書いた本文。報告では任意。
	Message string `json:"message"`
	// CharaID は報告するキャラ (報告のときだけ)。
	CharaID string `json:"charaID"`
	// Reason は報告の理由 (報告のときだけ。例: "inappropriate")。
	Reason string `json:"reason"`
	// Reply は報告するキャラの返事の文 (報告のときだけ。ユーザーが見て送るもの)。
	Reply string `json:"reply"`
	// AppVersion はアプリのバージョン (任意)。
	AppVersion string `json:"appVersion"`
}
