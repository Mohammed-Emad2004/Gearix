using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Options;
using Shopify.Application.Services;

namespace Shopify.Api.Controllers;

[ApiController]
[AllowAnonymous]
[Route("api/payments/egyptian-banks")]
public sealed class EgyptianBankDirectoryController(
    IEgyptianBankDirectoryRepository repository,
    IOptions<MultiPaymentOptions> options) : ControllerBase
{
    public const string ReferenceDisclaimer =
        "Reference information only. Bank and card product are customer-declared and are not independently verified against the Stripe card issuer. Published credit limits are informational and do not represent a customer's available credit.";

    [HttpGet]
    [ProducesResponseType(typeof(EgyptianBankDirectoryResponseDto), StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status503ServiceUnavailable)]
    public async Task<IActionResult> Get(CancellationToken cancellationToken)
    {
        if (!options.Value.Enabled || !options.Value.BankDirectoryEnabled)
            return StatusCode(StatusCodes.Status503ServiceUnavailable);

        var banks = await repository.GetActiveAsync(cancellationToken);
        return Ok(new EgyptianBankDirectoryResponseDto(true, ReferenceDisclaimer, banks));
    }
}
