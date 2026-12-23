# The request the local service provider sent us cannot be honoured — an
# unknown procedure, a country with no provider, an evidence type absent from
# the directory. These drive a 422 back to that caller, because the fault is
# theirs.
class EbmsError < StandardError
end
