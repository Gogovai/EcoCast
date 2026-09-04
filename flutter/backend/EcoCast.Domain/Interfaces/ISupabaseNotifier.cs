using EcoCast.Domain.Entities;
using System.Threading;
using System.Threading.Tasks;

namespace EcoCast.Domain.Interfaces;

public interface ISupabaseNotifier
{
    Task NotifyGiftAsync(GiftTransaction transaction, CancellationToken cancellationToken = default);
}
