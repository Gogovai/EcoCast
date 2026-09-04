using Microsoft.EntityFrameworkCore;
using EcoCast.Infrastructure.Data;

namespace EcoCast.Infrastructure.Repositories;

public class Repository<TEntity>(EcoCastDbContext dbContext) : IRepository<TEntity>
    where TEntity : class
{
    protected DbSet<TEntity> Set => dbContext.Set<TEntity>();

    public Task<TEntity?> GetByIdAsync(Guid id, CancellationToken cancellationToken = default) =>
        Set.FindAsync([id], cancellationToken).AsTask();

    public Task<IReadOnlyList<TEntity>> ListAsync(CancellationToken cancellationToken = default) =>
        Set.AsNoTracking().ToListAsync(cancellationToken)
            .ContinueWith(task => (IReadOnlyList<TEntity>)task.Result, cancellationToken);

    public Task AddAsync(TEntity entity, CancellationToken cancellationToken = default) =>
        Set.AddAsync(entity, cancellationToken).AsTask();

    public void Update(TEntity entity) => Set.Update(entity);

    public void Remove(TEntity entity) => Set.Remove(entity);
}
