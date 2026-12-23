# Chapter 4.8 asks the log for the type and the content of the *first* part,
# together, and of the part carrying the evidence for the type and the content
# identifier, « for evidence content referenced using `rim:RepositoryItemRef`
# elements ». Hence one value: a part that could not be read at all writes
# nothing rather than a row asserting what it cannot show.
#
# None is guaranteed well formed on the way in: `mime_type` is nil when an
# arriving `eb:PartInfo` declares no `MimeType` property, and what a
# correspondent sent is kept as sent.
#
# `content` carries no uniform encoding, and must not be assumed to: the RegRep
# body is tagged UTF-8 without being validated as such, where the evidence keeps
# the bytes it arrived or was read as. Nothing transcodes either — the evidence
# is hashed and handed to the requester as the bytes it is.
MimePart = Data.define(:mime_type, :content_id, :content)
